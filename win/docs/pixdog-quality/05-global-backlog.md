# PixDog 全局优化任务排序

共 169 个独立任务，编号为跨阶段稳定引用。表内名次从 1 到 169，同优先级跨模块排序。优化任务的效果、成本与标准详见各项链接。

先按发行阻断与整体品质影响确定 P0–P4。各档内部优先考虑玩家接触频度、首次体验、对操作和信息判断的影响，再考虑现有差距、复用收益、交付成本及长期性能。相近项目优先安排可先验收的基础状态或共用能力。名次表达投入优先级，实际执行允许按前置依赖拆开验收、并行制作。

同一流程的层次分别验收。例如正式入局由 TEC-001 验收发布配置隔离、UI-001 验收玩家从入口完成操作；FLW-002 验收恢复语义、HUD-040 验收玩家所见提示。首次场景遮挡由 FLW-001 验收出生链路，WLD-004验收几何，CHR-001验收视模。实现时复用共同状态，避免平行开发互不兼容的逻辑。

阶段 A 基线与阻塞，B 主链路与样板，C 全内容推广，D 异常与规模复核，E 发行候选。E 的可选项依资源与回归结果决定是否进入发行包。证据状态、工期分配与完整字段随任务本卡跟踪。

「实施记录」列链接至修改和验证对应编号子项的批次。破折号表示待关联实施证据。单项关闭以对应卡片的完整验收条件为准。新增批次记录后运行 `py -3 win/tools/update_quality_index.py` 更新链接。

## P0 发行与核心体验阻断 · 26 项

| 全局序 | 编号 | 优化项 | 计划批次 | 实施记录 |
| ---: | --- | --- | --- | --- |
| 001 | [PD-TEC-006](04-world-flow-technical.md#pd-tec-006--核心行为重放和客户端预测回归门) | 核心行为、重放和客户端预测回归门 | A | [1](../18-PIXDOG-QUALITY-WAVE-1.md) · [8](../25-PIXDOG-QUALITY-WAVE-8.md) · [10](../27-PIXDOG-QUALITY-WAVE-10.md) |
| 002 | [PD-TEC-001](04-world-flow-technical.md#pd-tec-001--正式玩家入口与开发入口边界) | 正式玩家入口与开发入口边界 | A | [8](../25-PIXDOG-QUALITY-WAVE-8.md) |
| 003 | [PD-UI-001](03-interface-hud.md#pd-ui-001-正常发行入口可入局) | 正常发行入口可入局 | B | — |
| 004 | [PD-FLW-001](04-world-flow-technical.md#pd-flw-001--初次入场与可读的出生机位) | 初次入场与可读的出生机位 | B | [1](../18-PIXDOG-QUALITY-WAVE-1.md) · [3](../20-PIXDOG-QUALITY-WAVE-3.md) · [9](../26-PIXDOG-QUALITY-WAVE-9.md) · [11](../28-PIXDOG-QUALITY-WAVE-11.md) |
| 005 | [PD-CHR-001](02-combat-character-audio.md#pd-chr-001-视模肩后相机与遮挡) | 视模、肩后相机与遮挡 | B | [1](../18-PIXDOG-QUALITY-WAVE-1.md) · [11](../28-PIXDOG-QUALITY-WAVE-11.md) |
| 006 | [PD-HUD-001](03-interface-hud.md#pd-hud-001-将开发诊断从公开-hud-移出) | 将开发诊断从公开 HUD 移出 | B | [1](../18-PIXDOG-QUALITY-WAVE-1.md) |
| 007 | [PD-HUD-002](03-interface-hud.md#pd-hud-002-局内生命与治疗状态表) | 局内生命与治疗状态表 | B | [1](../18-PIXDOG-QUALITY-WAVE-1.md) · [7](../24-PIXDOG-QUALITY-WAVE-7.md) |
| 008 | [PD-HUD-005](03-interface-hud.md#pd-hud-005-武器栏弹匣和备弹信息) | 武器栏、弹匣和备弹信息 | B | [1](../18-PIXDOG-QUALITY-WAVE-1.md) · [7](../24-PIXDOG-QUALITY-WAVE-7.md) |
| 009 | [PD-CMB-001](02-combat-character-audio.md#pd-cmb-001-有效开火与拒绝分流) | 有效开火与拒绝分流 | B | [7](../24-PIXDOG-QUALITY-WAVE-7.md) |
| 010 | [PD-CMB-002](02-combat-character-audio.md#pd-cmb-002-命中受伤及击杀的来源归属) | 命中、受伤及击杀的来源归属 | B | [7](../24-PIXDOG-QUALITY-WAVE-7.md) |
| 011 | [PD-UI-004](03-interface-hud.md#pd-ui-004-连接加载超时与返回) | 连接、加载、超时与返回 | B | [1](../18-PIXDOG-QUALITY-WAVE-1.md) · [6](../23-PIXDOG-QUALITY-WAVE-6.md) |
| 012 | [PD-FLW-002](04-world-flow-technical.md#pd-flw-002--丢线诊断重试与恢复) | 丢线诊断、重试与恢复 | B | [1](../18-PIXDOG-QUALITY-WAVE-1.md) · [6](../23-PIXDOG-QUALITY-WAVE-6.md) · [8](../25-PIXDOG-QUALITY-WAVE-8.md) |
| 013 | [PD-HUD-040](03-interface-hud.md#pd-hud-040-玩家可控的网络状态反馈) | 玩家可控的网络状态反馈 | B | [1](../18-PIXDOG-QUALITY-WAVE-1.md) · [6](../23-PIXDOG-QUALITY-WAVE-6.md) · [8](../25-PIXDOG-QUALITY-WAVE-8.md) |
| 014 | [PD-UI-024](03-interface-hud.md#pd-ui-024-模态输入失焦和鼠标捕获) | 模态输入、失焦和鼠标捕获 | B | [1](../18-PIXDOG-QUALITY-WAVE-1.md) · [6](../23-PIXDOG-QUALITY-WAVE-6.md) |
| 015 | [PD-HUD-006](03-interface-hud.md#pd-hud-006-战斗提示队列与可行动错误) | 战斗提示队列与可行动错误 | B | [1](../18-PIXDOG-QUALITY-WAVE-1.md) · [6](../23-PIXDOG-QUALITY-WAVE-6.md) |
| 016 | [PD-CMB-003](02-combat-character-audio.md#pd-cmb-003-多人特效预算与视野边界) | 多人特效预算与视野边界 | B | [7](../24-PIXDOG-QUALITY-WAVE-7.md) · [9](../26-PIXDOG-QUALITY-WAVE-9.md) |
| 017 | [PD-UI-018](03-interface-hud.md#pd-ui-018-分辨率超宽与面板安全区) | 分辨率、超宽与面板安全区 | B | [6](../23-PIXDOG-QUALITY-WAVE-6.md) · [9](../26-PIXDOG-QUALITY-WAVE-9.md) |
| 018 | [PD-AUD-001](02-combat-character-audio.md#pd-aud-001-音量总线混音余量与设置) | 音量总线、混音余量与设置 | B | [2](../19-PIXDOG-QUALITY-WAVE-2.md) |
| 019 | [PD-HUD-021](03-interface-hud.md#pd-hud-021-拆出活动调试命令与压缩控制面板) | 拆出活动调试命令与压缩控制面板 | B | [1](../18-PIXDOG-QUALITY-WAVE-1.md) · [8](../25-PIXDOG-QUALITY-WAVE-8.md) |
| 020 | [PD-UI-019](03-interface-hud.md#pd-ui-019-暂停继续与返回大厅) | 暂停、继续与返回大厅 | B | [1](../18-PIXDOG-QUALITY-WAVE-1.md) |
| 021 | [PD-FLW-003](04-world-flow-technical.md#pd-flw-003--常规死亡守护者回归及活动观战) | 常规死亡、守护者回归及活动观战 | B | [3](../20-PIXDOG-QUALITY-WAVE-3.md) |
| 022 | [PD-FLW-004](04-world-flow-technical.md#pd-flw-004--活动中断与恢复体验) | 活动中断与恢复体验 | A／D | — |
| 023 | [PD-TEC-003](04-world-flow-technical.md#pd-tec-003--输入到画面延迟网络确认与验证预算) | 输入到画面延迟、网络确认与验证预算 | A／D | [8](../25-PIXDOG-QUALITY-WAVE-8.md) · [9](../26-PIXDOG-QUALITY-WAVE-9.md) · [10](../27-PIXDOG-QUALITY-WAVE-10.md) · [11](../28-PIXDOG-QUALITY-WAVE-11.md) |
| 024 | [PD-TEC-002](04-world-flow-technical.md#pd-tec-002--500-实际参与者的有效容量试验) | 500 实际参与者的有效容量试验 | D | [8](../25-PIXDOG-QUALITY-WAVE-8.md) · [9](../26-PIXDOG-QUALITY-WAVE-9.md) · [10](../27-PIXDOG-QUALITY-WAVE-10.md) · [11](../28-PIXDOG-QUALITY-WAVE-11.md) |
| 025 | [PD-TEC-005](04-world-flow-technical.md#pd-tec-005--发行可用的资源权属台账) | 发行可用的资源权属台账 | A／E | [8](../25-PIXDOG-QUALITY-WAVE-8.md) |
| 026 | [PD-TEC-004](04-world-flow-technical.md#pd-tec-004--洁净-windows-可复现包与固化清单) | 洁净 Windows 可复现包与固化清单 | A／E | [8](../25-PIXDOG-QUALITY-WAVE-8.md) |

## P1 显著提升游玩与第一印象 · 111 项

| 全局序 | 编号 | 优化项 | 计划批次 | 实施记录 |
| ---: | --- | --- | --- | --- |
| 027 | [PD-WLD-004](04-world-flow-technical.md#pd-wld-004--场景几何攀爬边缘与镜头遮挡) | 场景几何、攀爬边缘与镜头遮挡 | B／C | [1](../18-PIXDOG-QUALITY-WAVE-1.md) · [11](../28-PIXDOG-QUALITY-WAVE-11.md) |
| 028 | [PD-HUD-010](03-interface-hud.md#pd-hud-010-准星可读性与模式态) | 准星可读性与模式态 | B／C | [5](../22-PIXDOG-QUALITY-WAVE-5.md) |
| 029 | [PD-HUD-039](03-interface-hud.md#pd-hud-039-战斗-hud-在高亮背景下逐帧可读) | 战斗 HUD 在高亮背景下逐帧可读 | B／C | [12](../29-PIXDOG-QUALITY-WAVE-12.md) |
| 030 | [PD-UI-020](03-interface-hud.md#pd-ui-020-设置页入口与选项导航) | 设置页入口与选项导航 | B／C | [1](../18-PIXDOG-QUALITY-WAVE-1.md) |
| 031 | [PD-UI-022](03-interface-hud.md#pd-ui-022-按键灵敏度与冲突提示) | 按键、灵敏度与冲突提示 | B／C | [9](../26-PIXDOG-QUALITY-WAVE-9.md) · [10](../27-PIXDOG-QUALITY-WAVE-10.md) · [11](../28-PIXDOG-QUALITY-WAVE-11.md) |
| 032 | [PD-HUD-035](03-interface-hud.md#pd-hud-035-出生选择和倒计时的界面提示) | 出生选择和倒计时的界面提示 | B／C | [1](../18-PIXDOG-QUALITY-WAVE-1.md) |
| 033 | [PD-HUD-037](03-interface-hud.md#pd-hud-037-压制安全区保护和其他控制状态) | 压制、安全区、保护和其他控制状态 | B／C | [12](../29-PIXDOG-QUALITY-WAVE-12.md) |
| 034 | [PD-WLD-013](04-world-flow-technical.md#pd-wld-013--建造区免伤区与服务区视觉边界) | 建造区、免伤区与服务区视觉边界 | B／C | [2](../19-PIXDOG-QUALITY-WAVE-2.md) |
| 035 | [PD-CMB-004](02-combat-character-audio.md#pd-cmb-004-命中准星的类型与消隐) | 命中准星的类型与消隐 | B／C | [2](../19-PIXDOG-QUALITY-WAVE-2.md) |
| 036 | [PD-UI-023](03-interface-hud.md#pd-ui-023-音频与画面舒适选项) | 音频与画面舒适选项 | B／C | [1](../18-PIXDOG-QUALITY-WAVE-1.md) · [9](../26-PIXDOG-QUALITY-WAVE-9.md) |
| 037 | [PD-UI-021](03-interface-hud.md#pd-ui-021-显示应用回退和持久化) | 显示应用、回退和持久化 | B／C | [9](../26-PIXDOG-QUALITY-WAVE-9.md) |
| 038 | [PD-CMB-005](02-combat-character-audio.md#pd-cmb-005-伤害数字的排版锚点与合并) | 伤害数字的排版、锚点与合并 | B／C | [2](../19-PIXDOG-QUALITY-WAVE-2.md) |
| 039 | [PD-CMB-025](02-combat-character-audio.md#pd-cmb-025-受击偏色与装备轮廓保持) | 受击偏色与装备轮廓保持 | B／C | [1](../18-PIXDOG-QUALITY-WAVE-1.md) |
| 040 | [PD-CMB-007](02-combat-character-audio.md#pd-cmb-007-枪口闪光按枪族分形) | 枪口闪光按枪族分形 | B／C | [1](../18-PIXDOG-QUALITY-WAVE-1.md) |
| 041 | [PD-CMB-008](02-combat-character-audio.md#pd-cmb-008-后坐视觉镜头与瞄准隔离) | 后坐视觉、镜头与瞄准隔离 | B／C | [1](../18-PIXDOG-QUALITY-WAVE-1.md) |
| 042 | [PD-HUD-007](03-interface-hud.md#pd-hud-007-换弹空匣与射击禁用-hud) | 换弹、空匣与射击禁用 HUD | B／C | [2](../19-PIXDOG-QUALITY-WAVE-2.md) |
| 043 | [PD-CMB-012](02-combat-character-audio.md#pd-cmb-012-最后一发空膛与备弹不足) | 最后一发、空膛与备弹不足 | B／C | [1](../18-PIXDOG-QUALITY-WAVE-1.md) |
| 044 | [PD-CHR-003](02-combat-character-audio.md#pd-chr-003-下身步态与上身动作优先级) | 下身步态与上身动作优先级 | B／C | [14](../31-PIXDOG-QUALITY-WAVE-14.md) |
| 045 | [PD-CHR-002](02-combat-character-audio.md#pd-chr-002-足底锁定与八向步态) | 足底锁定与八向步态 | B／C | [14](../31-PIXDOG-QUALITY-WAVE-14.md) |
| 046 | [PD-AUD-002](02-combat-character-audio.md#pd-aud-002-每个枪族的识别音色) | 每个枪族的识别音色 | B／C | [8](../25-PIXDOG-QUALITY-WAVE-8.md) |
| 047 | [PD-AUD-003](02-combat-character-audio.md#pd-aud-003-命中受伤治疗与击杀的听觉语法) | 命中、受伤、治疗与击杀的听觉语法 | B／C | [2](../19-PIXDOG-QUALITY-WAVE-2.md) · [8](../25-PIXDOG-QUALITY-WAVE-8.md) |
| 048 | [PD-AUD-005](02-combat-character-audio.md#pd-aud-005-高频声部优先级与重新使用) | 高频声部优先级与重新使用 | B／C | [8](../25-PIXDOG-QUALITY-WAVE-8.md) |
| 049 | [PD-HUD-008](03-interface-hud.md#pd-hud-008-持续低血和受伤提示分离) | 持续低血和受伤提示分离 | B／C | [13](../30-PIXDOG-QUALITY-WAVE-13.md) |
| 050 | [PD-CMB-014](02-combat-character-audio.md#pd-cmb-014-受伤边缘与来源提示) | 受伤边缘与来源提示 | B／C | [13](../30-PIXDOG-QUALITY-WAVE-13.md) |
| 051 | [PD-HUD-003](03-interface-hud.md#pd-hud-003-护甲部位与失效状态) | 护甲部位与失效状态 | B／C | [13](../30-PIXDOG-QUALITY-WAVE-13.md) |
| 052 | [PD-CMB-006](02-combat-character-audio.md#pd-cmb-006-命中落点与材质分型) | 命中落点与材质分型 | B／C | [10](../27-PIXDOG-QUALITY-WAVE-10.md) |
| 053 | [PD-CMB-015](02-combat-character-audio.md#pd-cmb-015-护甲减伤提示及装备丢失边界) | 护甲减伤提示及装备丢失边界 | B／C | [13](../30-PIXDOG-QUALITY-WAVE-13.md) |
| 054 | [PD-HUD-009](03-interface-hud.md#pd-hud-009-世界实体血条聚焦与拥挤限制) | 世界实体血条聚焦与拥挤限制 | B／C | [5](../22-PIXDOG-QUALITY-WAVE-5.md) |
| 055 | [PD-WLD-002](04-world-flow-technical.md#pd-wld-002--夜景曝光与危险信号配色) | 夜景曝光与危险信号配色 | B／C | [12](../29-PIXDOG-QUALITY-WAVE-12.md) |
| 056 | [PD-WLD-016](04-world-flow-technical.md#pd-wld-016--三角火焰与重装危险区域交叠) | 三角火焰与重装危险区域交叠 | B／C | [2](../19-PIXDOG-QUALITY-WAVE-2.md) |
| 057 | [PD-WLD-005](04-world-flow-technical.md#pd-wld-005--aoi战争迷雾与实体出现) | AOI、战争迷雾与实体出现 | B／C | [16](../33-PIXDOG-QUALITY-WAVE-16.md) |
| 058 | [PD-CMB-009](02-combat-character-audio.md#pd-cmb-009-曳光轨迹与粒距) | 曳光轨迹与粒距 | B／C | [15](../32-PIXDOG-QUALITY-WAVE-15.md) |
| 059 | [PD-CMB-010](02-combat-character-audio.md#pd-cmb-010-换弹节点与完成真值) | 换弹节点与完成真值 | C | [2](../19-PIXDOG-QUALITY-WAVE-2.md) |
| 060 | [PD-AUD-004](02-combat-character-audio.md#pd-aud-004-远近方位与在场出声策略) | 远近、方位与在场出声策略 | B／C | [8](../25-PIXDOG-QUALITY-WAVE-8.md) |
| 061 | [PD-CMB-018](02-combat-character-audio.md#pd-cmb-018-炸弹预警与爆破三段) | 炸弹预警与爆破三段 | C | [16](../33-PIXDOG-QUALITY-WAVE-16.md) |
| 062 | [PD-CMB-019](02-combat-character-audio.md#pd-cmb-019-怪物三个攻击族的前兆与有效区) | 怪物三个攻击族的前兆与有效区 | C | [16](../33-PIXDOG-QUALITY-WAVE-16.md) |
| 063 | [PD-HUD-038](03-interface-hud.md#pd-hud-038-随操作完成自动淡出的首局提示) | 随操作完成自动淡出的首局提示 | B／C | [9](../26-PIXDOG-QUALITY-WAVE-9.md) |
| 064 | [PD-UI-007](03-interface-hud.md#pd-ui-007-官方服务器列表真实状态) | 官方服务器列表真实状态 | C | [15](../32-PIXDOG-QUALITY-WAVE-15.md) |
| 065 | [PD-UI-003](03-interface-hud.md#pd-ui-003-会话状态与大厅身份区) | 会话状态与大厅身份区 | C | [14](../31-PIXDOG-QUALITY-WAVE-14.md) |
| 066 | [PD-UI-002](03-interface-hud.md#pd-ui-002-启动标识首帧与缺件错误) | 启动标识、首帧与缺件错误 | C | [15](../32-PIXDOG-QUALITY-WAVE-15.md) |
| 067 | [PD-UI-017](03-interface-hud.md#pd-ui-017-字体在干净系统上稳定呈现) | 字体在干净系统上稳定呈现 | B／C | — |
| 068 | [PD-UI-016](03-interface-hud.md#pd-ui-016-像素科幻界面视觉体系) | 像素科幻界面视觉体系 | B／C | — |
| 069 | [PD-UI-015](03-interface-hud.md#pd-ui-015-按钮及标签完整状态) | 按钮及标签完整状态 | C | [16](../33-PIXDOG-QUALITY-WAVE-16.md) |
| 070 | [PD-UI-005](03-interface-hud.md#pd-ui-005-大厅首页首屏信息层级) | 大厅首页首屏信息层级 | C | [16](../33-PIXDOG-QUALITY-WAVE-16.md) |
| 071 | [PD-UI-006](03-interface-hud.md#pd-ui-006-可游玩星球卡片与地图预览) | 可游玩星球卡片与地图预览 | C | [16](../33-PIXDOG-QUALITY-WAVE-16.md) |
| 072 | [PD-FLW-014](04-world-flow-technical.md#pd-flw-014--冲突键位输入模态与反馈节奏) | 冲突键位、输入模态与反馈节奏 | B／C | [10](../27-PIXDOG-QUALITY-WAVE-10.md) · [11](../28-PIXDOG-QUALITY-WAVE-11.md) |
| 073 | [PD-TEC-007](04-world-flow-technical.md#pd-tec-007--画质梯度帧时屏幕和图形驱动矩阵) | 画质梯度、帧时、屏幕和图形驱动矩阵 | D | — |
| 074 | [PD-TEC-008](04-world-flow-technical.md#pd-tec-008--同屏视觉对象池上限和优先级) | 同屏视觉对象池、上限和优先级 | D | — |
| 075 | [PD-TEC-010](04-world-flow-technical.md#pd-tec-010--活动复制视图分发和慢连接背压) | 活动复制、视图分发和慢连接背压 | D | [10](../27-PIXDOG-QUALITY-WAVE-10.md) · [11](../28-PIXDOG-QUALITY-WAVE-11.md) |
| 076 | [PD-TEC-011](04-world-flow-technical.md#pd-tec-011--移动与远端模型抖动的表现验证) | 移动与远端模型抖动的表现验证 | D | — |
| 077 | [PD-TEC-012](04-world-flow-technical.md#pd-tec-012--长时间耐久快照和房间收尾) | 长时间耐久、快照和房间收尾 | D | — |
| 078 | [PD-HUD-036](03-interface-hud.md#pd-hud-036-击杀播报自体死亡和死因呈现) | 击杀播报、自体死亡和死因呈现 | C | [3](../20-PIXDOG-QUALITY-WAVE-3.md) |
| 079 | [PD-CMB-017](02-combat-character-audio.md#pd-cmb-017-击倒死亡和战利品出现的先后) | 击倒、死亡和战利品出现的先后 | C | [3](../20-PIXDOG-QUALITY-WAVE-3.md) |
| 080 | [PD-CMB-011](02-combat-character-audio.md#pd-cmb-011-换枪确认收枪与举枪) | 换枪确认、收枪与举枪 | C | [12](../29-PIXDOG-QUALITY-WAVE-12.md) |
| 081 | [PD-CMB-013](02-combat-character-audio.md#pd-cmb-013-刀与工程锤接触表现) | 刀与工程锤接触表现 | C | [11](../28-PIXDOG-QUALITY-WAVE-11.md) |
| 082 | [PD-CMB-026](02-combat-character-audio.md#pd-cmb-026-武器辨识轮廓与近景材质) | 武器辨识轮廓与近景材质 | C | — |
| 083 | [PD-CHR-006](02-combat-character-audio.md#pd-chr-006-双手握点与视模动作) | 双手握点与视模动作 | C | — |
| 084 | [PD-CHR-005](02-combat-character-audio.md#pd-chr-005-跳跃落地与翻越连贯性) | 跳跃、落地与翻越连贯性 | C | — |
| 085 | [PD-CHR-008](02-combat-character-audio.md#pd-chr-008-阵营职业与敌我远距辨识) | 阵营、职业与敌我远距辨识 | C | — |
| 086 | [PD-CHR-011](02-combat-character-audio.md#pd-chr-011-人形死亡身体收尾与重生姿态) | 人形死亡、身体收尾与重生姿态 | C | [3](../20-PIXDOG-QUALITY-WAVE-3.md) |
| 087 | [PD-CHR-012](02-combat-character-audio.md#pd-chr-012-骨犬压制的起手维持解除) | 骨犬压制的起手、维持、解除 | C | — |
| 088 | [PD-AUD-007](02-combat-character-audio.md#pd-aud-007-机械换弹切枪与空膛提示音) | 机械换弹、切枪与空膛提示音 | C | — |
| 089 | [PD-AUD-006](02-combat-character-audio.md#pd-aud-006-脚步地表与落地) | 脚步、地表与落地 | C | — |
| 090 | [PD-AUD-008](02-combat-character-audio.md#pd-aud-008-近战空气声接触声和施工声) | 近战空气声、接触声和施工声 | C | [11](../28-PIXDOG-QUALITY-WAVE-11.md) |
| 091 | [PD-AUD-009](02-combat-character-audio.md#pd-aud-009-怪物爆破与炮台的威胁层) | 怪物、爆破与炮台的威胁层 | C | — |
| 092 | [PD-HUD-012](03-interface-hud.md#pd-hud-012-背包整体信息与空态) | 背包整体信息与空态 | C | — |
| 093 | [PD-HUD-004](03-interface-hud.md#pd-hud-004-饱食消耗品与钱的显示权重) | 饱食、消耗品与钱的显示权重 | C | [14](../31-PIXDOG-QUALITY-WAVE-14.md) |
| 094 | [PD-HUD-013](03-interface-hud.md#pd-hud-013-背包栏位切换等待成功与失败) | 背包栏位切换等待、成功与失败 | C | [4](../21-PIXDOG-QUALITY-WAVE-4.md) |
| 095 | [PD-HUD-015](03-interface-hud.md#pd-hud-015-搜取交互的准星提示和关闭) | 搜取交互的准星提示和关闭 | C | [4](../21-PIXDOG-QUALITY-WAVE-4.md) · [5](../22-PIXDOG-QUALITY-WAVE-5.md) |
| 096 | [PD-FLW-005](04-world-flow-technical.md#pd-flw-005--世界拾取满栏和同时争取物品) | 世界拾取、满栏和同时争取物品 | C | [4](../21-PIXDOG-QUALITY-WAVE-4.md) |
| 097 | [PD-HUD-017](03-interface-hud.md#pd-hud-017-搜取并发与过期回执) | 搜取并发与过期回执 | D | [4](../21-PIXDOG-QUALITY-WAVE-4.md) |
| 098 | [PD-HUD-016](03-interface-hud.md#pd-hud-016-搜取活动中的兼容目标和交换预览) | 搜取活动中的兼容目标和交换预览 | C | [4](../21-PIXDOG-QUALITY-WAVE-4.md) |
| 099 | [PD-FLW-015](04-world-flow-technical.md#pd-flw-015--物品使用读条合成与一次扣发) | 物品使用、读条、合成与一次扣发 | C | — |
| 100 | [PD-HUD-014](03-interface-hud.md#pd-hud-014-道具使用完成与中止) | 道具使用、完成与中止 | C | — |
| 101 | [PD-HUD-018](03-interface-hud.md#pd-hud-018-商店世界导航与入店通道) | 商店世界导航与入店通道 | C | [4](../21-PIXDOG-QUALITY-WAVE-4.md) |
| 102 | [PD-FLW-006](04-world-flow-technical.md#pd-flw-006--商店进出中断与占用反馈) | 商店进出、中断与占用反馈 | C | [4](../21-PIXDOG-QUALITY-WAVE-4.md) |
| 103 | [PD-WLD-007](04-world-flow-technical.md#pd-wld-007--集市建筑外壳入口与站点动线) | 集市建筑外壳、入口与站点动线 | C | — |
| 104 | [PD-HUD-019](03-interface-hud.md#pd-hud-019-四柜台商品卡及可买原因) | 四柜台商品卡及可买原因 | C | [4](../21-PIXDOG-QUALITY-WAVE-4.md) |
| 105 | [PD-HUD-020](03-interface-hud.md#pd-hud-020-购买及合成-pending成交与失败) | 购买及合成 pending、成交与失败 | C | [4](../21-PIXDOG-QUALITY-WAVE-4.md) |
| 106 | [PD-WLD-001](04-world-flow-technical.md#pd-wld-001--战区分区与远中近构图) | 战区分区与远中近构图 | C | — |
| 107 | [PD-WLD-003](04-world-flow-technical.md#pd-wld-003--地面铺路节奏与远距离闪烁) | 地面、铺路节奏与远距离闪烁 | C | — |
| 108 | [PD-WLD-006](04-world-flow-technical.md#pd-wld-006--地图外缘与地标剪影) | 地图外缘与地标剪影 | C | — |
| 109 | [PD-WLD-012](04-world-flow-technical.md#pd-wld-012--飞船外观落地和撤离) | 飞船外观、落地和撤离 | C | — |
| 110 | [PD-WLD-011](04-world-flow-technical.md#pd-wld-011--资源受损销毁与再生预警) | 资源受损、销毁与再生预警 | C | — |
| 111 | [PD-TEC-009](04-world-flow-technical.md#pd-tec-009--地形加载道具实例和活动遮罩增量) | 地形加载、道具实例和活动遮罩增量 | D | — |
| 112 | [PD-UI-009](03-interface-hud.md#pd-ui-009-武器库实模预览与阅读构图) | 武器库实模预览与阅读构图 | C | — |
| 113 | [PD-UI-010](03-interface-hud.md#pd-ui-010-武器库预览语义和交互) | 武器库预览语义和交互 | C | [15](../32-PIXDOG-QUALITY-WAVE-15.md) |
| 114 | [PD-UI-011](03-interface-hud.md#pd-ui-011-基础角色外观预览与确认) | 基础角色外观预览与确认 | C | — |
| 115 | [PD-UI-012](03-interface-hud.md#pd-ui-012-特殊外观页的可用范围) | 特殊外观页的可用范围 | C | [15](../32-PIXDOG-QUALITY-WAVE-15.md) |
| 116 | [PD-FLW-011](04-world-flow-technical.md#pd-flw-011--停伤开放建造抽取和撤离的阶段切换) | 停伤、开放建造、抽取和撤离的阶段切换 | C | — |
| 117 | [PD-HUD-024](03-interface-hud.md#pd-hud-024-活动预警保留升级与时间校准) | 活动预警保留、升级与时间校准 | C | [2](../19-PIXDOG-QUALITY-WAVE-2.md) |
| 118 | [PD-HUD-023](03-interface-hud.md#pd-hud-023-活动阶段飞船生命与补给仪表) | 活动阶段、飞船生命与补给仪表 | C | [2](../19-PIXDOG-QUALITY-WAVE-2.md) |
| 119 | [PD-HUD-022](03-interface-hud.md#pd-hud-022-角色职责冷却和职业装备保管) | 角色职责、冷却和职业装备保管 | C | [8](../25-PIXDOG-QUALITY-WAVE-8.md) |
| 120 | [PD-FLW-009](04-world-flow-technical.md#pd-flw-009--穿越活动区域时的职业与武器状态) | 穿越活动区域时的职业与武器状态 | C | — |
| 121 | [PD-HUD-026](03-interface-hud.md#pd-hud-026-建造轮盘边界解锁与取消) | 建造轮盘边界、解锁与取消 | C | [8](../25-PIXDOG-QUALITY-WAVE-8.md) |
| 122 | [PD-HUD-027](03-interface-hud.md#pd-hud-027-建造放置原因与成功确认) | 建造放置原因与成功确认 | C | — |
| 123 | [PD-FLW-008](04-world-flow-technical.md#pd-flw-008--放置时显示失败原因与施工进度) | 放置时显示失败原因与施工进度 | C | — |
| 124 | [PD-HUD-028](03-interface-hud.md#pd-hud-028-补给拆包引导进度和入库确认) | 补给拆包引导、进度和入库确认 | C | — |
| 125 | [PD-FLW-007](04-world-flow-technical.md#pd-flw-007--拆补给确认取消与容量竞争) | 拆补给确认、取消与容量竞争 | C | — |
| 126 | [PD-HUD-029](03-interface-hud.md#pd-hud-029-施工维修拆除选中和资源结果) | 施工、维修、拆除选中和资源结果 | C | — |
| 127 | [PD-WLD-015](04-world-flow-technical.md#pd-wld-015--工事建造完成损坏拆除与支撑垮塌) | 工事建造完成、损坏、拆除与支撑垮塌 | C | — |
| 128 | [PD-HUD-030](03-interface-hud.md#pd-hud-030-炮台操作弹药自动与离开) | 炮台操作、弹药、自动与离开 | C | — |
| 129 | [PD-FLW-016](04-world-flow-technical.md#pd-flw-016--炮台进入被占失效退出) | 炮台进入、被占、失效、退出 | C | — |
| 130 | [PD-HUD-031](03-interface-hud.md#pd-hud-031-医疗治疗目标状态和可用原因) | 医疗治疗目标、状态和可用原因 | C | — |
| 131 | [PD-HUD-032](03-interface-hud.md#pd-hud-032-打印复活队列可视化) | 打印复活队列可视化 | C | — |
| 132 | [PD-FLW-010](04-world-flow-technical.md#pd-flw-010--医疗打印队列与批次) | 医疗打印队列与批次 | C | — |
| 133 | [PD-HUD-033](03-interface-hud.md#pd-hud-033-守护者小地图图例可见性和相机焦点) | 守护者小地图图例、可见性和相机焦点 | C | — |
| 134 | [PD-HUD-034](03-interface-hud.md#pd-hud-034-守护者编组命令状态与路点) | 守护者编组、命令状态与路点 | C | — |
| 135 | [PD-FLW-013](04-world-flow-technical.md#pd-flw-013--守护者相机框选与命令结果) | 守护者相机、框选与命令结果 | C | — |
| 136 | [PD-HUD-025](03-interface-hud.md#pd-hud-025-活动结果画面与回归自由战斗) | 活动结果画面与回归自由战斗 | C | [2](../19-PIXDOG-QUALITY-WAVE-2.md) |
| 137 | [PD-FLW-012](04-world-flow-technical.md#pd-flw-012--双结局贡献结算与恢复混战) | 双结局、贡献结算与恢复混战 | C | — |

## P2 完善常见内容与状态 · 25 项

| 全局序 | 编号 | 优化项 | 计划批次 | 实施记录 |
| ---: | --- | --- | --- | --- |
| 138 | [PD-TEC-013](04-world-flow-technical.md#pd-tec-013--固定镜头的画面和逐事件验证流水线) | 固定镜头的画面和逐事件验证流水线 | D | — |
| 139 | [PD-TEC-014](04-world-flow-technical.md#pd-tec-014--正式出错回退与可导出诊断) | 正式出错回退与可导出诊断 | D | — |
| 140 | [PD-HUD-011](03-interface-hud.md#pd-hud-011-指北针与地标方向) | 指北针与地标方向 | C／D | [5](../22-PIXDOG-QUALITY-WAVE-5.md) |
| 141 | [PD-WLD-019](04-world-flow-technical.md#pd-wld-019--兼容渲染下的阴影与接触深度) | 兼容渲染下的阴影与接触深度 | C／D | — |
| 142 | [PD-WLD-009](04-world-flow-technical.md#pd-wld-009--水面岸边与桥面清晰度) | 水面、岸边与桥面清晰度 | C／D | — |
| 143 | [PD-WLD-008](04-world-flow-technical.md#pd-wld-008--墙围栏与小道具的材质分工) | 墙、围栏与小道具的材质分工 | C／D | — |
| 144 | [PD-CHR-004](02-combat-character-audio.md#pd-chr-004-原地转身与急停重心) | 原地转身与急停重心 | C／D | — |
| 145 | [PD-AUD-010](02-combat-character-audio.md#pd-aud-010-界面点击菜单层与错误提示音) | 界面点击、菜单层与错误提示音 | C／D | [2](../19-PIXDOG-QUALITY-WAVE-2.md) |
| 146 | [PD-CMB-020](02-combat-character-audio.md#pd-cmb-020-炮台状态枪口与世界可见反馈) | 炮台状态、枪口与世界可见反馈 | C／D | — |
| 147 | [PD-CMB-021](02-combat-character-audio.md#pd-cmb-021-治疗发出到达与生效) | 治疗发出、到达与生效 | C／D | — |
| 148 | [PD-CMB-022](02-combat-character-audio.md#pd-cmb-022-颜料积累与关键区域可读性) | 颜料积累与关键区域可读性 | C／D | — |
| 149 | [PD-CMB-016](02-combat-character-audio.md#pd-cmb-016-活动暴击的专用标记) | 活动暴击的专用标记 | C／D | [15](../32-PIXDOG-QUALITY-WAVE-15.md) |
| 150 | [PD-HUD-041](03-interface-hud.md#pd-hud-041-飞行目标边缘指引与开发演示标记) | 飞行目标边缘指引与开发演示标记 | C／D | — |
| 151 | [PD-HUD-042](03-interface-hud.md#pd-hud-042-背包预览更新成本与画面稳定) | 背包预览更新成本与画面稳定 | D | — |
| 152 | [PD-UI-008](03-interface-hud.md#pd-ui-008-第三方服务器空态与禁用原因) | 第三方服务器空态与禁用原因 | C／D | [15](../32-PIXDOG-QUALITY-WAVE-15.md) |
| 153 | [PD-UI-013](03-interface-hud.md#pd-ui-013-活动资格与时间展示) | 活动资格与时间展示 | C／D | [16](../33-PIXDOG-QUALITY-WAVE-16.md) |
| 154 | [PD-UI-014](03-interface-hud.md#pd-ui-014-大厅页面与弹窗过渡) | 大厅页面与弹窗过渡 | C／D | — |
| 155 | [PD-WLD-017](04-world-flow-technical.md#pd-wld-017--补给包与其他箱体的世界语义) | 补给包与其他箱体的世界语义 | C／D | — |
| 156 | [PD-WLD-010](04-world-flow-technical.md#pd-wld-010--资源物件轮廓材料和落地) | 资源物件轮廓、材料和落地 | C／D | — |
| 157 | [PD-WLD-014](04-world-flow-technical.md#pd-wld-014--传送阵分型与出怪起手) | 传送阵分型与出怪起手 | C／D | — |
| 158 | [PD-CHR-007](02-combat-character-audio.md#pd-chr-007-六角色体素材质规格) | 六角色体素材质规格 | C／D | — |
| 159 | [PD-CHR-009](02-combat-character-audio.md#pd-chr-009-三类怪物形体与结构层级) | 三类怪物形体与结构层级 | C／D | — |
| 160 | [PD-CHR-010](02-combat-character-audio.md#pd-chr-010-怪物步态地速与悬停过渡) | 怪物步态地速与悬停过渡 | C／D | — |
| 161 | [PD-AUD-011](02-combat-character-audio.md#pd-aud-011-大厅市场与野外环境分层) | 大厅、市场与野外环境分层 | C／D | — |
| 162 | [PD-AUD-012](02-combat-character-audio.md#pd-aud-012-大厅主题活动分段与结算音乐) | 大厅主题、活动分段与结算音乐 | C／D | — |

## P3 细节与氛围 · 4 项

| 全局序 | 编号 | 优化项 | 计划批次 | 实施记录 |
| ---: | --- | --- | --- | --- |
| 163 | [PD-CMB-024](02-combat-character-audio.md#pd-cmb-024-毁坏碎块冲击尘与残骸终态) | 毁坏碎块、冲击尘与残骸终态 | E 后 | — |
| 164 | [PD-CMB-023](02-combat-character-audio.md#pd-cmb-023-弹壳热气与武器机械节拍) | 弹壳、热气与武器机械节拍 | E 后 | — |
| 165 | [PD-AUD-013](02-combat-character-audio.md#pd-aud-013-耳机与桌面音箱混音适配) | 耳机与桌面音箱混音适配 | E 后 | — |
| 166 | [PD-WLD-018](04-world-flow-technical.md#pd-wld-018--植被招牌与微氛围) | 植被、招牌与微氛围 | E 后 | — |

## P4 高级表现 · 3 项

| 全局序 | 编号 | 优化项 | 计划批次 | 实施记录 |
| ---: | --- | --- | --- | --- |
| 167 | [PD-UI-025](03-interface-hud.md#pd-ui-025-大厅环境的低幅动态层) | 大厅环境的低幅动态层 | E 后 | — |
| 168 | [PD-CHR-013](02-combat-character-audio.md#pd-chr-013-服装与待机微动) | 服装与待机微动 | E 后 | — |
| 169 | [PD-WLD-020](04-world-flow-technical.md#pd-wld-020--远景大气与城市动态层) | 远景大气与城市动态层 | E 后 | — |
