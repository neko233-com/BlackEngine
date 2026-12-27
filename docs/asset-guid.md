# 资产 GUID 与重命名/移动重构

为工程 `assets/` 下的每个文件维护稳定的 128 位 GUID 侧车（`.meta`），并提供改名、移动时自动重写项目引用的原子重构命令。资源图的 `scene`/`texture`/`audio` 叶子、材质层的 `source`、目录清单的 `file` 与场景节点的 `.glb` `mesh` 可直接写 `guid:<guid>`，分别由 `read-graph.ps1`、`texture-source.ps1`、`asset-library.ps1` 与 `read-scene.ps1` 在烘焙/导入阶段解析为实际文件路径（Editor 场景预览同步解析）；manifest 固定为路径合同，验证显式拒绝其中的 `guid:` 引用。GUID 是资产的长期身份：文件改名或移动后 GUID 不变，`resolve`、`refs` 与 GUID 图引用仍能找到同一资产。

## 侧车格式

资产旁的同名 `.meta` 文件保存格式、GUID 和可选的纹理设置。使用 UTF-8 无 BOM，单行 LF。已有的双字段记录继续有效。

```json
{"format":"be.asset/1","guid":"cb8970e96dea4b6189a239d101f8c0a0"}
```

- GUID 为 32 位小写十六进制 UUIDv4（第 13 位为 `4`，第 17 位为 `8`、`9`、`a`、`b`）。不是内容哈希，也不作为安全凭据。
- 范围是工程 `assets/` 下递归的普通文件，包括场景、图、贴图、模型、音频和目录清单。扫描跳过名称以 `~` 结尾的条目，不把 `.meta` 当作新资产。
- 路径按 UTF-16 代码单元计数，含 `assets/` 和目录分隔符。资产路径最多 4091，文件名最多 250，各目录名最多 255。追加 `.meta` 后上限分别为 4096 和 255。仅更改大小写时使用独立的同目录临时名，无需再缩短文件名。详见[长路径与分发边界](windows-long-paths.md)。
- 资产或目录出现符号链接/重解析点、侧车格式错误、GUID 非法或重复、存在无主侧车（资产已删除但 `.meta` 还在）时拒绝操作，不会猜测或静默丢弃。资产文件缺失对应侧车时 `verify` 拒绝，`ensure` 补建。
- 新建侧车与改写文档都写入同目录临时文件后原子移动；无法覆盖时清理临时文件并失败。

## 按平台设置纹理

`ensure` 为新纹理和图层描述文件生成如下配置。旧侧车缺失的字段按默认值读取，无需批量迁移。仅在需要调整单个资产时使用 `asset texture`。打包参数决定本次读取的字段，侧车不保存当前平台、缓存路径或打包时间。

```json
{"format":"be.asset/1","guid":"cb8970e96dea4b6189a239d101f8c0a0","texture":{"android":"astc","ios":"astc","windows":"bc7","macos":"rgba8","linux":"rgba8","web":"rgba8","wechat":"rgba8","douyin":"rgba8","taptap":"rgba8"}}
```

Android 和 iOS 默认 ASTC 4×4 LDR，Windows 默认 BC7。上述平台均可对文字、像素图或不支持压缩格式的目标设备选择 `rgba8`。其余平台当前使用 `rgba8`。同一 GPU 纹理数组的所有层共享格式，任一层或描述文件显式要求无损时，该平台的整组使用 RGBA8。详见[增量打包](asset-graph.md)。

## 命令

在引擎根目录用 pwsh 7.7+：

```powershell
pwsh -NoProfile -File ./tools/be.ps1 asset ensure PROJECT
pwsh -NoProfile -File ./tools/be.ps1 asset verify PROJECT
pwsh -NoProfile -File ./tools/be.ps1 asset texture PROJECT assets/ui.png ios rgba8
pwsh -NoProfile -File ./tools/be.ps1 asset cook PROJECT ios
pwsh -NoProfile -File ./tools/be.ps1 asset resolve PROJECT ASSET_OR_GUID
pwsh -NoProfile -File ./tools/be.ps1 asset refs PROJECT [ASSET_OR_GUID]
pwsh -NoProfile -File ./tools/be.ps1 asset pin PROJECT [ASSET_OR_GUID]
pwsh -NoProfile -File ./tools/be.ps1 asset rename PROJECT ASSET_OR_GUID NEW_NAME
pwsh -NoProfile -File ./tools/be.ps1 asset move PROJECT ASSET_OR_GUID NEW_PATH
```

全部命令向标准输出写一行 JSON，格式字段为 `blackengine.asset/1`。

| 命令 | 行为 | 输出 |
| --- | --- | --- |
| `ensure` | 校验已有侧车；只给缺失侧车的资产生成新 GUID。重复执行不改变已有侧车字节 | `action=ensure`、`assets`、`guids`、`created`、`existing` |
| `texture` | 按路径或 GUID 定位，更新一个平台。已有配置相同时跳过写入 | `changed`、`guid`、`texture` |
| `cook` | 预生成目标平台指定资源组，省略组名时使用图的默认组 | `cooked`、`reused`、`texture` |
| `verify` | 校验侧车完整、无重复/无主，并扫描支持文档中的引用，确认目标存在且大小写精确 | `action=verify`、`assets`、`guids`、`references`、`files` |
| `resolve` | 用 `assets/...` 路径或 32 位 GUID 查询同一资产，路径不对应文件系统实际大小写时失败 | `action=resolve`、`guid`、`path` |
| `refs` | 列出从文档字段指向资产的引用边，可按资产路径或 GUID 过滤；不修改文件 | `action=refs`、`count`、`references[{file,field,target,guid,value}]` |
| `pin` | 把资源图（`blackengine.graph/1`）、材质层（`be.layers/1`）、目录清单（`*.catalog.json`）与 JSON 场景（`be.scene/1`）中的路径叶子原子改写为 `guid:<guid>`；可选资产或 GUID 只转换指向该资产的边；带选择器且无匹配时输出 0 条 | `action=pin`、`references`、`files` |
| `rename` | 只改文件名（同目录），`NEW_NAME` 不能含路径；大小写差异也可用 | `action=rename`、`guid`、`from`、`to`、`references`、`files` |
| `move` | 把资产移动到 `assets/` 下的新路径，只创建缺少的目录；目标必须不存在 | `action=move`、同上传记字段 |

`refs` 的 `guid` 对资产目标填写侧车 GUID，对 `entry` 等非资产文件为空字符串。`references` 是重写并发生变化的引用条数，`files` 是被重写的文档数。

`rename` 和 `move` 可先预览，再应用已确认的改动。预览返回旧路径、新路径、GUID、将建目录、文件前后 SHA-256 和引用字段前后值，全程只读。`--apply --expect` 重新计算计划；选择的资产、侧车字节或引用改动发生变化时拒绝提交。直接调用和现有 Editor 操作仍可一步执行。同一工程内的资产命令串行完成，各工程可独立并行。

```powershell
$plan = pwsh -NoProfile -File ./tools/be.ps1 asset move PROJECT ASSET_OR_GUID NEW_PATH --preview | ConvertFrom-Json
$plan.changes
pwsh -NoProfile -File ./tools/be.ps1 asset move PROJECT ASSET_OR_GUID NEW_PATH --apply --expect $plan.planSha256
```

扫描按文件复用相同的相对路径解析，每次只检查一次同一个引用目标。Apple Silicon 上，同一临时工程内 1,400 条指向同一模型的引用，往返移动预热后各测六次，耗时中位数从 4,549 毫秒降至 379 毫秒。不同工程结构和磁盘需单独测量。

示例（测试中模板工程的实际输出）：

```json
{"format":"blackengine.asset/1","action":"ensure","assets":13,"guids":13,"created":13,"existing":0}
{"format":"blackengine.asset/1","action":"verify","assets":13,"guids":13,"references":27,"files":5}
{"format":"blackengine.asset/1","action":"move","guid":"fd9c1cf4dc9748728e797d9f3f22b273","from":"assets/models/orbit.glb","to":"assets/art/characters/orbit.glb","references":9,"files":2}
```

## 支持的引用位置

引用目标按文档所在目录解析，`blackengine.project.json` 例外按工程根解析。路径使用正斜线；扫描器严格解析 JSON，未知 JSON 格式不处理。

| 文档 | 字段 | 相对基准 |
| --- | --- | --- |
| `blackengine.project.json` | `entry`、`scene`、`graph`、`preview`、`gameplay` | 工程根 |
| `blackengine.graph/1`（`*.graph.json` 或任意 `assets/` JSON） | `assets.<id>.scene`、`.texture`、`.audio`；值可为相对路径或 `guid:<32位UUIDv4>` | 文档所在目录（GUID 通过侧车解析） |
| `be.layers/1` | `layers[].source`；值可为相对路径或 `guid:<32位UUIDv4>` | 文档所在目录（GUID 通过侧车解析） |
| `*.catalog.json` 的 JSON 数组 | 每项 `file`；值可为相对路径或 `guid:<32位UUIDv4>` | 文档所在目录（GUID 通过侧车解析） |
| `be.scene/1`（`.scene`、`.scene.json`） | `nodes[].mesh` 中带路径或扩展名的模型路径，或 `guid:<32位UUIDv4>`；`cube`、`plane`、`pyramid`、`empty` 内置网格跳过 | 文档所在目录（GUID 通过侧车解析） |

## 图、材质层、目录清单与场景的 GUID 引用与 pin

`blackengine.graph/1` 的 `scene`、`texture`、`audio`、`be.layers/1` 的每层 `source`、`*.catalog.json` 的每项 `file` 以及 `be.scene/1` 节点的 `.glb` `mesh` 可写 `guid:<32位小写UUIDv4>`。`tools/read-graph.ps1`、`tools/texture-source.ps1`、`tools/asset-library.ps1` 与 `tools/read-scene.ps1` 仅在含 GUID 引用时扫描文档所在目录（资产树）下的 `.meta` 侧车：

- 侧车必须是有效 `be.asset/1`，无链接，最多 65536 个，单文件不超过 1024 字节。格式错误、重复或未知 GUID 会被拒绝。图、材质层、场景及资产库导入器从资产目录开始扫描，侧车相对该目录最多 4089 个单元，另为 `assets/` 保留 7 个。
- 目录清单的 `file` 仍受库格式限制，最长 512 个单元、最多 24 段，每段不超过 127。GUID 解析成功后仍须满足使用方的格式约束。
- 图解析结果必须仍能通过原有 `Source-File` 校验（相对图目录、组件名、扩展名与大小上限），返回计划中的 `Assets.<id>.Value`/`Selected` 为实际文件绝对路径。因此 `cook-graph.ps1`、`project-graph.ps1`、`publish-bundle.ps1`、`player.ps1` 与 `live-graph.ps1` 无需理解 GUID 即可使用；`-Inspect` 仍显示作者写的值。
- [资源图](../tools/cook-graph.ps1)和[独立烘焙](../tools/cook-texture.ps1)通过同一套 [GUID 索引](../tools/asset-guid-map.ps1)解析每层文件，检查相对路径、文件名、扩展名、链接和 32 MiB 输入上限。Wang 在私有目录内把调色板或静态 RGB8/RGBA8 PNG 烘焙为 BTX1 或 BTX2。缓存按层顺序、格式和源内容计算。移动资产与侧车后按新文件路径报告依赖，未改内容的层组可以复用。
- 目录清单解析结果取代 GUID 路径后仍走原有 `Get-LibraryFile` 校验（相对库 `assets/` 目录、路径组件、链接）并计算 SHA-256；`be library verify` 与 `be library import` 对清单中的 GUID 一视同仁，导入的 WAL1 对象布局不变。
- 场景解析结果必须仍为 `.glb` 且通过原有模型路径组件、链接、扩展名、单文件 32 MiB / 总量 64 MiB / 最多 64 个模型预算；返回文档的 `nodes[].mesh`、`-InspectModels` 与 `-Dependencies` 使用解析后的实际路径，因此 `cook-scene.ps1`、`cook-graph.ps1`、`player.ps1` 与 `mini-game.ps1` 照常工作。
- 只用路径引用的旧图/旧层/旧清单/旧场景不触发侧车扫描，行为不变。
- `be asset pin PROJECT [ASSET_OR_GUID]` 把图、材质层、目录清单与场景中目标为工程资产的路径叶子改写为 `guid:<guid>`，带选择器时只改与该资产对应的边；写入前严格校验 JSON，写入后重新扫描，失败回滚。manifest 修改前仍用 `rename`/`move`。
- `verify`/`refs` 支持图、材质层、目录清单与场景的 GUID 引用：`refs` 的 `target` 是当前解析出的资产路径，`guid` 是同一 GUID，`value` 保留 `guid:...` 原文；未知或格式错误的 GUID 引用让 `verify` 失败。
- `rename`/`move` 不改写 GUID 引用（GUID 未变，无需改图/层/清单/场景），只统计实际改写的路径引用。手动把资产文件与 `.meta` 一起改名/移动后，`verify`、`read-graph.ps1`、`texture-source.ps1`、`asset-library.ps1`、`read-scene.ps1` 与后续烘焙依旧解析到新路径。

## 重构语义与失败保护

`rename` / `move` 在写入任何文件前完成全部预检和编辑计算：

1. 工程必须已通过完整侧车校验；源资产必须存在且大小写精确，目标是 `assets/` 下的新路径且不与现有资产、侧车或目录冲突。
2. `blackengine.project.json` 固定的启动场景 `scene` 与资源图 `graph` 不能移动或改名；否则 `project-graph.ps1` 会拒绝工程。需要换路径时先改工程合同，而不是只挪文件。
3. 所有现有引用必须解析到存在的文件（大小写精确、无链接）；任一坏引用让命令整体失败。
4. 指向源资产的路径引用改写为新相对路径；被移动文档自身内部的相对引用也会按新目录重新计算（例如把 `assets/items.catalog.json` 移到 `assets/models/` 时 `models/part.glb` 会变为 `part.glb`）。`guid:` 引用保持不变。
5. 新路径必须仍符合对应格式的引擎规则：图、图层、场景模型、目录清单都不允许 `..` 或 `./` 开头，组件字符/保留名/扩展名按现有读取器规则校验。会产生引擎无法读取的引用时命令拒绝执行（例如把位于子目录的文档移到另一层后需要 `../` 的场景）。
6. 资产文件与 `.meta` 一起移动，GUID 与侧车字节不变；大小写改名经过临时名两步完成。随后原子改写受影响的文档，并用同一校验器重新扫描结果。
7. 任何移动、写入或复检失败都会回滚已写文档、可逆移动资产与侧车，并清理本次新建的空目录。

不自动做下列事情（避免误改）：

- `.wang` 源码里的字符串路径字面量不改写；业务代码请用项目资源图或自己的绑定层。模板里的 `src/gameplay.wang` 不引用 `assets/` 文件路径。
- 目前 `blackengine.graph/1` 叶子、`be.layers/1` 的 `source`、`*.catalog.json` 的 `file` 与 `be.scene/1` 的 `.glb` `mesh` 支持 `guid:` 引用并由烘焙/导入工具链解析。manifest 固定为字面路径合同：`entry`/`scene`/`graph`/`preview`/`gameplay` 只接受工程相对路径，`verify` 对其中任何 `guid:` 值显式拒绝，`project-graph.ps1` 继续要求启动场景/资源图为 `assets/main.scene` / `assets/game.graph.json`，不提供 manifest pin。烘焙产物与玩家运行时消费解析后的路径，不在运行时读 `.meta`。
- 一次只移动一个文件，不批量移动目录；旧版行格式场景、YAML 场景以及 `assets/` 之外的包资源不在扫描范围。Editor 的 Project 面板现在可显示/复制高亮文件 GUID，并通过 F2 / Ctrl+Shift+M 提示框调用受信 CLI 执行重命名/移动重构（见下节），但 Inspector 拖放引用与导入流程尚未接入这些命令；没有前台 GUI 像素/交互验收。
- 不是内容哈希；替换文件内容不会改变 GUID，复制侧车会得到重复 GUID 并被拒绝。移动前请保留副本或版本控制。

## 编辑器 Project 面板

- [AssetGuid.wang](../editor/src/AssetGuid.wang) 的 `Valid(guid)` 校验 32 位小写 UUIDv4。`ParseMeta(text)` 只接受规范单行 `be.asset/1` 侧车，最多 1024 字符，拒绝乱序、额外字段、错误版本或无效 GUID。`FormatMeta(guid)`、`Reference(guid)` 与 `Caption(zh,guid)` 对无效 GUID 返回空字符串。
- [Browser.wang](../editor/src/Browser.wang) 的 `SelectedPath(b)` 返回当前高亮文件。`GuidAt(b,path)` 校验路径及侧车并读取 GUID，缺失或损坏时返回空字符串。`CopyGuid(b)` 刷新后写入剪贴板。高度足够时，Project 面板在列表底部显示 GUID 与 Copy 按钮。
- 高亮文件后，按 `F2` 打开重命名提示，按 `Ctrl+Shift+M` 打开移动提示。`RenameTarget`、`MoveTarget` 和 `SafeAssetPath` 先校验资产路径及文件名。输入期间不会写入工程。按 Esc 取消，按 Enter 提交到 `Host.AssetRefactor`。Windows 的这条路径需要随引擎提供 `tools/asset-guid.ps1`。CLI 的 `rename` 只接受新文件名，`move` 接受完整的工程相对目标路径。前台交互和实际平台支持另行验证。
- `Source.GlbPath` 接受 `guid:<uuid>`。加载 GUID 网格时，[Models.wang](../editor/src/Models.wang) 用 `Sys.FsWalk` 扫描资产树的 `.meta`，用 `Host.Snapshot` 读取最多 1024 字节。模型键保留 GUID，实际读取与预算按解析后的 `.glb` 文件计算。无效、缺失和重复的 GUID 会被拒绝。
- 无窗口验证（2026-12-18）：

```text
wang check src/main.wang -> ok: 175 module(s), 3492 function(s), 315 struct(s)
wang test tests/AssetGuid.test.wang -j 1 -> 4 passed, 0 skipped, 0 failed
wang test tests/Document.test.wang -j 1 -> 8 passed, 0 skipped, 0 failed
wang test tests/Browser.test.wang -j 1 -> 62 passed, 0 skipped, 0 failed
```

前台窗口像素、剪贴板实际写入、F2/Ctrl+Shift+M 按键路径与提示框真实点击、以及 Editor 内实际重构任务完成刷新未验证（未获前台测试授权）；提示状态/路径校验与 CLI 原子重构分别通过无窗口测试。

## 验收

```powershell
pwsh -NoProfile -File ./tools/test-asset-guid.ps1
pwsh -NoProfile -File ./tools/test-texture-cook.ps1
```

macOS 下的材质层回归覆盖 343 个单元的相对路径、改名后场景和纹理复用、单层改动引发局部重烘、损坏缓存重建和 4 项拒绝。512×512 PNG 输出 BTX1，双层材质输出 BTX2。Windows 实机未验证。

以下为 2026-12-18 的历史记录。当时材质层通过 Node 导入，当前两条烘焙入口均调用 Wang。

```json
{"asset":"ok","templateAssets":13,"templateRefs":27,"miniRefs":11,"rejections":39,"elapsedMs":28177}
```

```text
node --test tools/texture-import.test.mjs -> 7 passed, 0 failed
pwsh -NoProfile -File tools/test-asset-library.ps1
{"ok":true,"vm":"result: 2 passed, 0 skipped, 0 failed, 2 total","native":"native: 2 passed, 0 failed, 0 unsupported, 1 file(s)","readback":"Wang library PASS png=196947 audio_frames=7680","groups":8192,"selected":1,"aliases":4096,"objects":1,"ms":13075}
```

测试步骤：

- 用 `templates.ps1` 生成 demo3d（models）临时工程，确认 13 个资产生成侧车、重复 `ensure` 幂等且不改侧车字节、`verify` 统计 27 条引用、`resolve` 双向往返、`refs` 列出模型 9 条引用。
- 移动模型到新子目录后，场景 `mesh` 与 `catalog.file` 全部改写，GUID 与侧车字节保持；再改名图层文件、图层源贴图、移动音频与预览图、改名场景，每一步后 `verify`、`read-graph.ps1` 与 `project-graph.ps1` 仍可读取。
- 模板工程 `be asset pin` 将 4 条图引用、2 条材质层引用、1 条目录清单引用与 16 条场景模型引用转为 GUID（23 refs / 5 files）；随后手动移动音频与模型文件+`.meta`，`read-graph.ps1 -AssetGroup main` 与 `read-scene.ps1 -InspectModels` 仍解析到新路径；再用 `be asset move` 移动时返回 `references=0,files=0`，图/层/清单/场景无需改写。手动移动并工具移动 `stone.texture.json` 后图层 GUID 引用跟随，`texture-import.mjs` 实际烘焙材质层成功。
- 目录清单 GUID 在 `test-asset-library.ps1` 的隔离包中验证：`be library verify` 与 `import` 通过 GUID 解析 `选择.wav`，移动文件与 `.meta` 后仍通过并导入 1 个对象；畸形/未知 GUID、重复 GUID、坏侧车 4 项拒绝，`vm` 2/2、`native` 2/0 与回读 `Wang library PASS` 保持通过。
- 迷你工程验证目录清单自引用重基（`models/part.glb` → `part.glb`）与大小写改名（磁盘实际文件名、场景和清单同步更新），并用选择器 `pin assets/pixel.png` 只转换一条图引用；手动改名与工具移动后 `read-graph.ps1 -AssetGroup pixel` 始终解析到当前路径，`refs` 的 `guid`/`target` 同步更新。
- 39 个拒绝场景：重复/缺失/无主/格式错误 GUID、错误大小写或缺失引用、坏 JSON、路径穿越、目标已存在、相同路径、固定的 manifest 场景/图、图层路径规则冲突、未知 GUID/资产、未知或格式错误的 GUID 图引用、材质层引用、目录清单引用与场景模型引用（`verify`、`read-graph.ps1`、`asset-library.ps1`、`read-scene.ps1` 各自拒绝），manifest 的 scene/graph/preview 写入 `guid:` 时 `verify` 拒绝且 `project-graph.ps1` 拒绝场景/图合同（5 项），以及文档被独占锁定时移动、已写文档和新建目录的回滚。失败后原文件、引用、目录与 GUID 均保持可校验。
- 迷你工程在末尾用选择器 `pin assets/models/PART.glb` 同步转换场景与目录清单（2 refs / 2 files）；手动改名与工具移动模型后 `read-scene.ps1 -InspectModels` 依次解析到 `models/FINAL.glb`、`art/FINAL.glb`；未知/畸形场景 GUID 在 `verify` 与 `read-scene.ps1` 两端各自拒绝。
- Node 套件 `node --test tools/texture-import.test.mjs`：7 通过、0 失败；新增材质层 GUID 侧车解析、手动移动后仍烘焙、未知/畸形 GUID、重复/坏侧车拒绝与依赖路径追踪。

## 忽略规则（Unity 风格 `~` 后缀）

- `assets/` 下任意文件或目录名以 `~` 结尾（如 `assets/sprites~/`、`assets/draft.glb~`）会被资产管线忽略：不生成 `.meta`、不进入 GUID 索引、不参与 `read-graph` 解析、`texture-source.ps1` 图层扫描和 `asset-audit` 展开，编辑器 `AssetGuid.SafeAssetPath` 也拒绝这类路径。
- 与 Unity 的 `~` 约定一致，适合放测试资源、备份或草稿，不需要在导出前手动删除；不要依赖这些路径作为运行资产。
