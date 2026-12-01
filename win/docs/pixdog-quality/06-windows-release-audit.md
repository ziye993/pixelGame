# PixDog Windows 构建与资源权属核验

2026-12-01 · PD-TEC-004／005 · 以开发构建保留发行前证据

## 当前结果

从实际 Windows EXE 读取内嵌 Godot PCK v4，每条记录校验包内 MD5 并重算 SHA-256。第七批固定客户端的全包 SHA-256 为 `a663ce9fa5e5967522922c4e885ca955b9fc8bc9ae5049cae7eedef1ec49b7a7`。435 个数据条目对应 143 条素材及生成源记录。所有导入映射与 `mold/index` 模型键在包内均找到目标。 [全包清单](evidence/windows-candidate-wave7/pack-inventory.json) · [素材逐文件台账](evidence/windows-candidate-wave7/asset-rights.csv) · [Godot 同版本 PCK 读取源码](https://github.com/godotengine/godot/blob/ed1daf0bf/core/io/file_access_pack.cpp)

第七批 PCK 中包含 82 个 `tests/` 条目，对应 41 个脚本及其映射，包含两个渲染演示。还包含 `mold/activity/activity_models.blend` 的导入映射和可实例化场景。业务脚本、场景文本及模型索引均无该 `.blend` 引用，活动实际使用索引中逐件单独导入的 GLB。当前查到的旧 EXE、回滚包和仓库根目录概念图未作为独立条目塞进这份 PCK，概念图中的部分内容通过大厅图片现有副本入包。 [Windows 导出配置](../../client/export_presets.cfg) · [模型映射](../../client/mold/index) · [大厅资源路径](../../client/ui/home_lobby.gd)

## 双洁净目录重建

同机两份空目录从同一套 441 个冻结客户端文件重新生成 Godot 缓存。冻结时展开 `win/client/mold` 对 `win/mold` 的联接，移除旧本地 EXE、编辑缓存与已审批排除的活动制作源，然后按更新后的 Windows Desktop preset 导出。Windows 11 版本 `10.0.26200`，Godot `4.7.2.stable.official.ed1daf0bf`，Windows x86-64 模板。两边导入、导出及单独资源加载均退出 0。冻结源码来自有未提交改动的工作树，`HEAD` 只作参考，逐文件哈希记录本次输入。 [冻结输入、包清单和双包差异](evidence/windows-candidate-clean/pack-inventory.json) · [工具链与本地二进制指纹](evidence/windows-candidate-clean/toolchain-and-local-binaries.json)

- **内容闭合。** A、B 各 355 个包条目和 143 条素材或生成源。均无 `tests/` 和目标 Blend 的导入件。原第七批包到此快照少了 84 个测试及制作条目，多了 4 个新网络提示、音频脚本及对应映射。所有包内导入映射、60 个模型键、80 个应用字面资源路径均闭合。用同版本 Godot 仅挂载各 EXE 内嵌包，成功加载启动场景并实例化全部 60 个目录键。 [清洁重建台账](evidence/windows-candidate-clean/asset-rights.csv) · [实包加载工具](../../tools/verify_windows_pack.gd)
- **差异归因。** A 的 EXE SHA-256 为 `2f3791238b6548535ab6b4671d914d79e5aaee09c143c0defeeab4cc7db551c2`，B 为 `c07a448c2f3f136882b2294c38e4c336aef0d3d8a71cdd3f7d445f97ab9ad5f5`。两个包的路径集合完全一致。68 个变化的二进制场景经 Zstandard 解压逐字节比较，差异都落在 Godot 的 `PackedScene._bundled.node_ids` 数值数组，其余资源数据差异 0。成品校验应对单次经批准的确切二进制锁 SHA-256，重建对比保留可解释的节点 ID 原始差异。 [比较数据](evidence/windows-candidate-clean/pack-inventory.json) · [Godot 场景保存源码](https://github.com/godotengine/godot/blob/ed1daf0bf/scene/resources/packed_scene.cpp#L1667)
- **主机与分发边界。** 本机的 DevTools、包装程序与 Rust Release 二进制分别取指纹，已安装包装程序与当前 Rust 目标目录文件的哈希有差异。归档以文件路径和实测 SHA-256 为准。Windows 正式玩家入口、服务端支持包、符号与许可证材料由最终发行内容清单确定。

## 资源权属

CSV 的 `source` 为对应项目文件，`mold_keys` 给出实际嵌入索引使用的键，`pack_paths` 指向转换后的真实入包资源。原始文件与 PCK 导入件会各有一份 SHA-256。工作树与正在核验的旧包可能属于不同编辑时点，字段 `working_source_sha256` 记录取样时的工作树。空作者、空许可和各类 `pending` 表示证据未决。

- **Kenney Survival Kit 2.0。** 从作者账户的历史发布页取回 2024-04-03 的 2.0 压缩包。源 ZIP SHA-256 为 `c3586341b5932c87eb43d75d915434f47daed168b17ed36a03e8ca9977c7443e`，其中 `License.txt` 为 `62c8356876481204fa4d40dc59183dfed777adf987d7f2a1390fffe8a699f3ff`。22 件现有原始文件与压缩包内原件逐字节一致，包括 11 个模型和 11 个随目录复制的贴图，补上原 `SOURCES.md` 未列出的地上树。发布方标明 CC0 1.0 且署名可选。 [作者发布记录](https://opengameart.org/content/survival-kit) · [Kenney 版本页](https://kenney.nl/assets/survival-kit?part=e74a6542-3489-405c-878b-21b0d0393c81) · [CC0 1.0 正式文本](https://creativecommons.org/publicdomain/zero/1.0/)
- **Tripo3D 与旧 FBX。** `player_system` 所指 GLB 的项目来源记录为用户提供的 Tripo3D 导出。三个备用角色键实际走同一 `characterMedium.fbx`，这份 FBX 和 `survivorFemaleA.png` 未匹配上述 Kenney 原包。需实物凭证对应项目号、导出日期、生成账户与输入图权属，逐一记录外部贴图。当前 Tripo 条款用于定位应核对的条件，历史生成和账户事实仍需原始凭证。若备用模型无法证实，先替换为已有权属记录且相同角色尺寸的第一方兜底。 [原来源表](../../mold/SOURCES.md) · [可执行索引](../../client/mold/index) · [Tripo 条款 §5.2](https://www.tripo3d.ai/terms#5-2-ownership-and-intellectual-property-of-users)
- **阵营角色、角色封面和商店物件。** 六套角色、同目录贴图和 9 件士兵二进制动画逐文件列入台账。动作脚本内提及 Human Soldier Animations FREE 原始动作用途。需要原始包、许可版本与允许再分发至成品的证据，再核对本地重定向及混合输出。素材名与骨骼前缀只有检索用途。市场中四个角色、武器店和饰面按各自文件核对。大厅 6 张封面均在 `source/` 找到 SHA-256 完全相同的原图，证据路径写入台账。大厅背景、地图预览与封面应分别确认制作来源及宣传分发范围。 [角色动作源](../../client/presentation/voxel_character_art.gd) · [市场载入](../../client/presentation/market_plaza.gd) · [设计交接](../16-NEON-VOXEL-ART.md)
- **项目生成、字体与音频。** 地形、体素怪物、枪械与命中效果等主要生成脚本及音频合成脚本在台账中保留来源入口。项目文档可证明制作方式，权属确认仍需对应贡献者或提交及外部输入。PCK 未见字体文件或独立音频媒体。当前脚本通过 SystemFont 查询 Chakra Petch、Bahnschrift、Segoe UI、Microsoft YaHei 系和 Noto Sans 系。应在洁净 Windows 机核对中文回退，未来若随包带字体，按实际选择的字体二进制登记许可证和署名。 [字体栈](../../client/ui/home_lobby.gd) · [程序音频](../../client/audio/temporary_audio.gd)
- **可执行依赖。** Godot Windows 模板随 EXE 分发，发行清单要含同版本引擎 MIT 与组件通知。已从锁定的 Windows x86-64 Cargo 正常依赖树取各 crate 的声明许可。最终支持包还需按批准内容收集原通知文本，核定各双许可 crate 所采用条件。 [Godot 引擎许可](https://godotengine.org/license/) · [Godot 组件通知指引](https://docs.godotengine.org/en/stable/about/complying_with_licenses.html) · [Cargo 许可证快照](evidence/windows-candidate-clean/toolchain-and-local-binaries.json)

## 本地复核

清单检查用 Python 3.11+。场景节点 ID 比较用 Python 3.14+ 的标准库 Zstandard。发行前应先冻结当前批准输入，再用两个没有 import 缓存的独立工程目录导出。项目联接展开为普通 `mold/` 目录。将冻结工程路径交给 `--project`，以便包比对和候选源哈希对应同一份输入。

```powershell
$editor = (Resolve-Path win/tools/godot/editor/Godot_v4.7.2-stable_win64_console.exe).Path
$packCheck = (Resolve-Path win/tools/verify_windows_pack.gd).Path

& $editor --headless --editor --path $sourceA --import
& $editor --headless --path $sourceA --export-release "Windows Desktop" $candidateA
& $editor --headless --editor --path $sourceB --import
& $editor --headless --path $sourceB --export-release "Windows Desktop" $candidateB
& $editor --headless --main-pack $candidateA --script $packCheck --quit-after 5
& $editor --headless --main-pack $candidateB --script $packCheck --quit-after 5
python win/tools/audit_windows_candidate.py $candidateA --project $frozenSource --compare-to $candidateB --record-project-inputs --kenney-zip $kenneyZip --output $auditDirectory
```

命令中的工程与输出路径是本地绝对路径变量。Kenney ZIP 可先保存到本地。省略 ZIP 参数仍能复核包内容和动态索引，全套清单只在 ZIP 与 License.txt 两份原件指纹都吻合时登记 Kenney 许可。检查包内容时以验证输出、退出码及零缺失清单共同验收。

## 正式候选剩余验收

- **PD-TEC-004。** 对照正式 Windows 玩家入口、最终支持包和两个独立洁净 Windows 实例，验证安装、更新、启动、连局、地图、商店、设置和退出。逐条确认只存在批准资源且开发演示入口停用。本次双目录测试使用同一台已配置机器和开发项目模板。 [原始验收](04-world-flow-technical.md#pd-tec-004--洁净-windows-可复现包与固化清单) · [当前开发入口](../13-DEVELOPMENT-ENTRYPOINT-AND-BUILD.md) · [Steam 构建审查](https://partner.steamgames.com/doc/store/review_process)
- **PD-TEC-005。** 由项目权利方提供 Tripo 输入输出与账户记录、原始士兵动画包、市集和大厅来源及项目贡献权属。正式 Steam 包和商店宣传文件确定后，逐个哈希审计其权利条款、署名与 AI 素材申报所需事实。未能补证的资源按当前技术尺寸和美术方向找有明确权利的替代版本。 [原始验收](04-world-flow-technical.md#pd-tec-005--发行可用的资源权属台账) · [Steam 内容问卷](https://partner.steamgames.com/doc/gettingstarted/contentsurvey)
