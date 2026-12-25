# 按模块裁切 Player 和检查热更依赖

0.4.2 桌面 Full 包自带 `ModulePack` 和 Wang 编译器。[新建工程示例](frame-api.md)覆盖无窗口创建、高档裁切和清单回读。只读的 `plan`、`verify`、`check-update` 直接调用随包工具。下文涉及引擎路径库的构建示例仍需相应源码。

从工程根目录的 `game.modules.json` 决定要编译哪些玩法模块。构建使用同一份暂存源码生成 Player 入口和 `WANGWBC1` 字节码。可以先无窗口验证裁切策略，无需安装游戏平台 SDK。

## 在已有工程启用

在 BlackEngine 根目录运行。`init` 读取实际可达的项目源文件，默认写入 `disabled`，已有配置会拒绝覆盖。工程应有 `blackengine.project.json`、应用身份和 `src/gameplay.wang` 或 `src/GamePlay.wang`。不要在公共模板源目录写工程配置。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 modules init ./MyGame
pwsh -NoProfile -File ./tools/be.ps1 modules plan ./MyGame high windows
```

Windows 的 `src/Duo.wang` 存在时也是入口。初始化将它标为 Windows 专用。入口中没有直接导入的反射功能、脚本注册表、可选功能和测试集，需要作者在配置中明确。`init` 无法猜测这些动态依赖。

编辑器的 Build Settings 在有 gameplay 入口的 Demo2D / Demo3D 工程显示“模块裁剪”。缺少清单时，Windows 选择“生成模块清单”，macOS 和 Linux 选择“复制生成命令”，在 pwsh 运行后重新打开设置。打开面板不会写文件，已有但不可用的清单须先修复。代码见 [Settings](../editor/src/Settings.wang) 和 [Workspace](../editor/src/Workspace.wang)，真实窗口交互仍待验。

在 Windows 构建、Web、APK、AAB 或 iOS 工程导出中选择本次覆盖档位。“使用项目配置”读取文件里的 `level`。切换工程清除覆盖，选择不会修改磁盘文件。命令行对应 `tools/player.ps1 -Project ./MyGame -Target web -StripLevel high`，也可从既有的工程构建脚本传入 `-StripLevel`。Live 源码预览、双工程对照、只读场景探针和小游戏没有启用这条分发路径。

## 如何选择

术语参考 [Unity 6 的代码裁切设置](https://docs.unity3d.com/6000.0/Documentation/Manual/managed-code-stripping-configure.html) 和 [显式保留机制](https://docs.unity3d.com/6000.0/Documentation/Manual/managed-code-stripping-preserving.html)。这里的单位是**一个有稳定名称的项目 Wang 源模块**。不分析函数、字段或平台系统库的可达性。

| 档位 | 保留规则 | [ModuleGarden](../examples/ModuleGarden/game.modules.json) 的项目模块 | 实测 WBC 字节 |
|---|---|---|---:|
| `disabled` | 所有符合目标条件的运行时模块 | Game、Combat、Hud、Spark、Gallery | 2,714 |
| `low` | 从入口和保留项递归追踪必需及可选引用 | Game、Combat、Hud、Spark | 2,323 |
| `medium` | 入口和保留项的直接可选引用，再加全部必需引用 | Game、Combat、Hud | 1,937 |
| `high` | 入口、保留项及其必需引用 | Game、Combat | 1,571 |

表中每个归档还包含一个自动生成的入口。数据来自本机 macOS 目标的小样本，不能外推游戏安装包压缩率。缺少配置的旧项目使用原有源码依赖，明确选择低、中、高档时要求先初始化。`default` 是构建选项，不是文件中的枚举值。

- 格式为 `be.modules/1`。`modules` 中每项提供 `name` 和相对 `file`，可带 `references`、`optionalReferences`、`defineConstraints`、`includePlatforms`、`excludePlatforms` 和 `testAssembly`。`defines` 是本次条件集合。`preserve` 和 `exclude` 通过模块名显式保留或排除。
- 平台可选 `windows`、`macos`、`linux`、`web`、`android`、`ios` 和 `server`。平台名统一转小写。未知拼写、大小写归一后重复、同一平台同时列入包含和排除都会中止。模块名和条件符号保持原大小写。
- 各档都排除测试集并应用平台、条件和排除规则。缺失必需项、循环、重名、路径冲突和矛盾的选择会中止。真实源码中无条件 `import` 的模块必须存在，不能通过把引用改成 optional 来移除。
- 预览只解释选择。正式检查用同一个 Wang 编译器的 `package-graph --json --portable` 和 `build-lib`。会对照真实导入边、生成入口、选择集合、WBC 模块表及编译器报告。框架仍须走 [项目框架](project-framework.md) 既有暂存边界。可选库的 [语言包计划](optional-packages.md) 不会把额外源码或依赖安装钩子塞进 Player。

## 用本地样本检查

`ModuleGarden` 是编译与清单夹具，未提供可玩的场景。以下命令只在工程下的受管临时目录生成归档，结束时清除。更换任何输入后只验证受影响的档位。

```powershell
. ./scripts/guard.ps1
$lease = New-BeRunCache
try {
    $game = './examples/ModuleGarden'
    $base = Join-Path $lease.FullName 'base'
    $next = Join-Path $lease.FullName 'next'
    $report = & ./tools/be.ps1 modules build $game $base high macos | ConvertFrom-Json
    $report.plan.decisions
    & ./tools/be.ps1 modules verify $base
    $null = & ./tools/be.ps1 modules build $game $next medium macos
    # 预期抛出 module_not_in_player，基础包未包含 Hud
    & ./tools/be.ps1 modules check-update $base $next
} finally { Close-BeRunCache $lease }
```

相同产物可重复验证，已有不同内容的输出目录会拒绝覆盖。选择新目录再构建即可。模块缓存包含编译器指纹、宿主、目标、依赖图、清单和可达源码。命中会复核字节码和报告的 SHA-256 并重新生成清单。每项目、平台、等级只留一个槽，默认清理目标为 48 槽和 1 GiB。活跃、无归属标记、链接或混入其他文件的目录不会被清理。

### 在模板实际入口检查

以下命令二选一。只为所选模板初始化临时工程，按依赖图复制几何入口所需的文件，执行高档裁切。对照 Player 的实际导入与 Web 目标的 WBC 项目模块，然后用同一个暂存入口在宿主 VM 和 native 上检查双实例、移动、68 个姿态槽和重置。它不生成 Web 站点，不代替 `check --ownership`。

```powershell
pwsh -NoProfile -File ./tools/test-templates.ps1 -ModulePlayer demo3d
pwsh -NoProfile -File ./tools/test-templates.ps1 -ModulePlayer demo2d
```

### 可选库随导入关系裁切

启用项目配置后，用 [`be package plan`](optional-packages.md) 预览声明与锁。确认后将所需条目写入工程的 `wang.toml` 和 `wang.lock`。构建校验来源、入口和锁，只从引擎目录按实际导入图复制源码。只被已裁模块使用的库不会进入 Player 暂存目录。依赖整个引擎树或 Git 仓的库仍受各自平台边界约束。

[`PlayerPaths()`](../src/tools/OptionalPackages.wang) 有 **25 个本地包候选**。要知道某一包是否实际编入，查看该产物的 `compiled` 和 `imports`。一个包可包含多个源模块，`compiled` 还会计入工程入口等模块。

| 暂存与回读规则 | 包别名 |
|---|---|
| 按包内实际导入图选择源文件 | `gltf`、`mmd`、`ui`、`lib`、`motion`、`action_timing`、`i18n`、`text_animation`、`aseprite`、`obj`、`tiled`、`asset_audit` |
| [核准的单文件入口](optional-packages.md#新增-player-入口的-wbc-验收)，由保留的工程源码直接导入 | `desktop_pet`、`dungeon2d`、`lipsync`、`occlusion`、`postfx`、`vegetation`、`apv` |
| 可由工程直接导入，也可由下行的指定库导入 | `rendergraph`、`vfx` |
| 允许指定的相邻库或包内私有文件 | `srp`、`vfx_graph`、`live2d` |

`srp` 必须导入 `rendergraph`。`vfx_graph` 必须导入 `vfx` 和包内的 `GraphFile.wang`。`live2d` 必须导入包内的 `Document.wang`。工程不能直接导入这两个私有文件。只间接使用的相邻库必须上锁，暂存时不会被提升为工程直接依赖。实际检查由 [ModuleInventory](../src/tools/ModuleInventory.wang) 在编译器依赖图和清单回读时分别执行。

`pwsh -NoProfile -File ./tools/test-templates.ps1 -ModulePlayer demo3d -WithPackages` 在临时工程添加动作时序和伤害动效。高档显式保留 `Clock`，删除可选的 `DamageHud`。已核验高档暂存文件和 WBC 都保留 `action_timing` 且没有 `motion`。中档包含两者。暂存代码的事件前一刻、触发时、后一刻在 VM 和 native 上分别返回 -1、0、1。用中档候选更新高档基础包会得到 `module_not_in_player`。

`occlusion` 和 `rendergraph` 的 PlayerGeometry 样本回读到 5 个模块、51 个可执行方法、6 个接口声明，`wbcComplete=true`。含七个库的样本移除 PostFX 后，尝试用含 PostFX 的候选更新被拒绝。这里验证的是导入与裁切。两个渲染接口在宿主 VM 和 native 上用测试后端调用，未运行 GPU。

### 四库进入 Player 的实际对照

```powershell
pwsh -NoProfile -File ./tools/test-player-wbc-packages.ps1
```

在 macOS M4 上使用下节同一 Release 编译器。脚本为受管的 ModuleGarden 副本生成项目依赖和锁，使用 Web 策略构建 `server` WBC。`Hud` 是入口的直接可选模块。前两行用实际 `PlayerGeometry.wang` 暂存，导入图中的工程和库文件与 WBC 模块表相符。第三行保持中档及相同的工程模块和 HUD 函数签名，只改变导入，用于单独检查库恢复。三份清单都通过完整 WBC 核验。

| 设置 | 保留的库 | WBC 模块 | 可执行方法 | 库源文件 |
|---|---|---:|---:|---:|
| `medium` | SRP、APV、Live2D、VFXGraph，间接引入 RenderGraph 和 VFX | 14 | 249 | 8 |
| `high` | 随 HUD 一并裁掉 | 3 | 4 | 0 |
| `medium`，改为直接使用三个库 | APV、RenderGraph、VFX | 9 | 171 | 3 |

中档首组另有 3 个已核验的 RenderGraph 接口声明。暂存的玩法和 HUD 测试通过严格所有权、VM 和 native。它们检查玩法参数、渲染顺序与预算、探针采样、表情混合，以及 42 个粒子和哈希 `1153008816`。删除传递锁 `rendergraph` 后，构建报 `missing lock: rendergraph` 且未发布输出。向高档恢复首组会拒绝 `src/project/Hud.wang`。向第三组恢复首组时拒绝的是 `vendor/BlackEngine-SRP/src/ScriptablePipeline.wang`，均为 `module_not_in_player`。

该脚本只检查 Player 暂存、归档、回读、预检和暂存模块的宿主执行。未构建浏览器站点或平台发行包，未启动完整 Player、图形上下文或线上更新。

## 独立包的 WBC 复验

在仓根运行以下命令。只复验一个库时追加 `-Only VFXGraph`、`-Only SRP`、`-Only APV` 或 `-Only Live2D`。命令使用当前选择的 Wang，输出含编译器 SHA-256，所有工程与归档在受管临时目录内生成并清理。

```powershell
pwsh -NoProfile -File ./tools/test-package-wbc.ps1
```

macOS M4，Release 编译器 SHA-256 为 `DDB5D058041CF9B4A0AD36F05790B3DF0F9F921CE8D64C1FB5475DEB7E77829F`，目标 `server`。四个消费者均通过 `check --ownership`，各库 `wbcComplete=true`，未解析和跳过数均为 0。模块与方法数包含各自的测试入口和依赖。

| 库 | 模块数 | WBC 方法数 | 源码 VM 与独立 WBC 的一致输出 |
|---|---:|---:|---|
| VFXGraph | 6 | 112 | `particles=42 hash=1153008816` |
| SRP | 5 | 119 | `Half,Grade bytes=360` |
| APV | 4 | 111 | `probes=8 red=11,6` |
| Live2D | 5 | 110 | `flag=12.0 wind=6.0` |

[验收脚本](../tools/test-package-wbc.ps1) 对每个消费者分两步取证。

1. 用公开函数 `Probe` 运行 `build-lib . --target server -o probe.wanglib`。编译器默认生成 `wanglib/1`（魔数 `WANGWBC1`）及 `probe.pack.json`。[ModulePack](../src/tools/ModulePack.wang) 的 `archive` 入口核对两者。库编译不把程序入口 `main` 当作可执行库方法。
2. 将同一函数体放入 `main`，先运行源码 VM，再用 `build-bin src/main.wang --backend vm` 构建程序。[Wang 探针](../tests/PackageWbcProbe.wang) 从程序尾部提取和检查可执行 WBC，移入只有 `program.wanglib` 的独立目录，复核摘要后执行 `wang run program.wanglib`，逐行比较输出。实际执行的是第二步程序，第一步库归档只做结构和完整性检查。

这四项没有重现早期编译器在 `jsonwire.Scanner.digits` 处的未解析方法。上述方法数来自单独构建，不能相加推算共享依赖后的 Player 方法数。独立样本未测试 Full AOT、真实渲染、Cubism Core、其他平台或在线激活。

## 从成品读回

`be modules verify PLAYER_OR_DIR` 校验三个文件，`be modules check-update PLAYER_OR_DIR CANDIDATE_DIR` 先核实基础包，再对照候选。基础包由调用方选择，必须来自已确认的本地发布记录。命令不执行传入的程序。不要把候选自己当成基础包。

| 输入 | 读取位置 |
|---|---|
| 模块目录 | 根目录下的 `modules.json`、`gameplay.pack.json`、`gameplay.wanglib` |
| Web 输出目录 | 同一套文件，另对照 `index.html` 内 canvas 的应用身份、`data-modules` 清单摘要和 `data-game` 对应的 `gameplay.wasm` 实际 SHA-256 |
| Windows x64 Player EXE | [PE 资源表](https://learn.microsoft.com/en-us/windows/win32/debug/pe-format) 中的 [RT_RCDATA](https://learn.microsoft.com/en-us/windows/win32/menurc/resource-types) 311、312、313，依次对应上述三个文件 |
| Android APK / AAB | `assets/modules/` 或 `base/assets/modules/`，并对照同一模块下的 `assets/player.identity.json` |
| iOS 源码工程 ZIP | `Player/`，并对照 `player-identity.json`。不解析 IPA |

Windows 回读上限 256 MiB，移动容器 2 GiB。清单、编译报告及字节码分别限制为 4、1、16 MiB。发布脚本在最后一次移动到目的地之前重新验证对应容器或 Web 暂存目录的清单和字节码摘要。验证失败应先检查报错路径、原始导入边和编译报告，保留上一个有效产物。

`modules.json` 使用 `be.player-modules/1`，范围为 `gameplay-wbc`。检查 `plan.decisions`、`compiled`、`imports`、`wbcComplete`、`blocked` 和 `unresolvedMethods`。Windows、macOS、Linux、Web 分开记录 `platform`，这些配置目前都对应编译器的 `server` WBC target。Android 和 iOS 采用各自的 target。不能据此推断最终原生二进制符号、资源、SDK 或 GPU 着色器组成。

[WbcModules](../src/runtime/WbcModules.wang) 对照 WANGMETA、程序表和代码表。通过核验的虚接口声明单独计入 `declarations`，为零时省略该字段。缺失具体实现和 extern 仍会阻断。`methods` 可包含合成的全局初始化方法，[ModuleEvidence](../src/runtime/ModuleEvidence.wang) 对照报告的 `execution.wbc_methods` 时扣除这一项。`execution.requested=hybrid-aot-wbc` 也可能出现在纯 WBC 库报告中，判断时要检查实际区段与完整性。

**热更预检**要求基础和候选都完整，应用、平台、入口、包名、目标、ABI、声明数、元数据、全局布局、模块集合、导入关系和选择一致。存在未解析或跳过的方法、没有可执行 WBC、包含源码或原生代码段都会阻止热更预检。报告中的 `compatibilityOnly=true`、`installed=false` 只代表通过模块检查。清单校验和可检测文件错配，不能证明发布方身份。签名、受信基线、版本防回退、证书链、状态迁移及运行中安装仍需独立验收。资源更新、受信代码预览和这个门槛[分别管理](hot-reload.md)。

## 2026-12-22 本机增量证据

只测受影响的目标，例如 `pwsh -NoProfile -File ./tools/test-player-identity.ps1 -ModulePlayer web`。可替换为 `android`、`ios` 或 `windows`。测试使用真实目标 WBC 和最小容器夹具。Web 使用八字节的 WebAssembly 文件头，Windows 使用无可执行代码的资源表，移动端使用不可安装的 ZIP。

- `build` 是项目构建号，取值 1–9999。只改构建号从 1 到 2，WBC 复用缓存，清单摘要变化。未记录构建号的旧清单须重新生成。打包时核对同一产物的应用、版本、平台和构建号。热更预检分开报告 `baseBuild`、`candidateBuild` 和各自清单摘要，版本授权与防回退仍由发布流程处理。
- 四个目标的定向样本分别拒绝 Web 4 项、Android 3 项、iOS 2 项、Windows 1 项，包括 Web 清单混用、WASM 文件变化、移动容器内外构建号不符和传入错误构建号。Windows 资源表回读只核清单和两项配套数据，未读取 EXE 版本信息。

- macOS 上更改高档已裁模块命中缓存。把 Combat 的 20 改为 37 触发重编，摘要从 `84c9ee14…` 变为 `db9e57ca…`，模块兼容。恢复 Hud、改导出符号、跨平台混装、报告错配和改写选择均被拒绝。
- 同一 Web 目标的 Demo3D 为 7 个模块、83 个方法、82,209 字节，Demo2D 为 3 个模块、36 个方法、59,930 字节。两者均无未解析方法，实际 Player 引用和 WBC 项目模块一致。早先 Windows 双人样本保留 Duo，共 8 个编译模块。模板严格检查的跨帧借用问题独立记录在 [PLAN](../PLAN.md)。
- 移除自动读取旧版侧车文件后，`package-graph --json` 显示 `PlayerGeometry`、`Player`、`WindowsPlayer`、`web/Player` 各自可达的旧宿主和容器模块从 15 个变为 0。`PlayerGeometryMatchesGpuLayout` 在 VM 和 native 通过。显式 CLI 仍可处理旧测试向量。
- 原生 Wang 读取器通过无代码的 Windows 资源样本，移动端通过包含真实目标 WBC 的小型容器样本，身份错误、缺件、大小写重复和损坏资源均被拒绝。以上没有生成平台发行包，未验证 EXE 启动、MSI、平台签名、设备安装、图形按钮或线上热更。
