# 项目可选 Wang 库的离线预览

## Live2D 按项目启用

Live2D 默认关闭。执行 `be package status PROJECT live2d` 查看状态。用 `be package enable PROJECT live2d --model assets/hero/hero.model3.json` 选择模型并自动准备开源 Purism Core，用 `be live2d preview PROJECT` 运行原生预览，用 `be package disable PROJECT live2d` 停用。详见 [原生与 Web 调用示例](../packages/BlackEngine-Live2D/README.md)。

## 只读预览

0.4.2 桌面 Full 包自带 `PackageInspect`。在安装目录运行 `pwsh -NoProfile -File ./tools/be.ps1 package plan /path/to/project tween` 可预览 Git 依赖和锁候选，无需在 PATH 上安装 Git。命令只读取选定工程。工程外的缓存不可见时 `cacheVerified` 保持为假。`list` 同时列出源码库，选择 `gltf`、`ui` 等引擎路径库需要下述源码目录，安装版将返回 `engine source required`。

在 BlackEngine 根目录执行。命令只读项目和已存在的缓存，返回一行 JSON。不会拉取依赖、安装、更新锁、执行项目构建钩子或编辑模板。素材导入仍用 `be library`，引擎插件仍用 `Packages/manifest.json`，语言库用项目的 `wang.toml` 和 `wang.lock`。插件与语言库重名时拒绝计划。

```powershell
pwsh -NoProfile -File ./tools/be.ps1 package list
pwsh -NoProfile -File ./tools/be.ps1 package plan templates/sources/demo3d gltf mmd skinned_mesh ui
pwsh -NoProfile -File ./tools/be.ps1 package plan templates/sources/demo3d srp postfx vegetation occlusion apv
pwsh -NoProfile -File ./tools/be.ps1 package plan templates/sources/demo2d dungeon2d desktop_pet lipsync live2d vfx_graph
pwsh -NoProfile -File ./tools/be.ps1 package plan templates/sources/demo2d camera input tween
pwsh -NoProfile -File ./tools/be.ps1 package plan examples/optional-gameplay camera
pwsh -NoProfile -File ./tools/be.ps1 package verify examples/ChronoArena
```

| 输入别名 | 来源与边界 |
| --- | --- |
| `wjson` | [wang-json](../examples/optional-gameplay/wang.lock) v0.1.0。可直接声明，也可只由以下四库引入。 |
| `camera`、`input`、`inventory`、`tween` | [独立 Git 仓库](../examples/optional-gameplay/wang.toml)，四库共用 `wjson`。正式 v0.1.0 的严格所有权检查[仍有阻塞](../examples/optional-gameplay/Ownership.md)。 |
| `gui` | [ChronoArena](../examples/ChronoArena/wang.lock) 使用 v0.4.0，[Shader2d](../packages/shader2d/wang.lock) 使用 v0.3.3。单选默认 0.4.0，已有声明保留原标签。 |
| `gltf`、`mmd`、`ui`、`lib`、`motion` | 仓内路径包，分别提供 glTF、MMD、UI 预设、素材库及伤害动效。 |
| `action_timing`、`i18n`、`text_animation` | 动作时间轴、界面本地化和文字动效。 |
| `aseprite`、`tiled`、`obj`、`asset_audit` | Aseprite、Tiled 地图和 OBJ 读取，以及资产审查。 |
| `image_view`、`video`、`vfx_render` | 依赖引擎源码树的图片预览、视频及粒子渲染。 |
| `vfx`、`vfx_graph` | [粒子模拟](../packages/vfx/src/Vfx.wang) 和 [VFXGraph](../packages/BlackEngine-VFXGraph/wang.toml)。后者通过同级目录依赖前者。 |
| `apv`、`occlusion`、`vegetation` | [探针体积](../packages/BlackEngine-APV/wang.toml)、[遮挡策略](../packages/BlackEngine-Occlusion/wang.toml)、[植被](../packages/BlackEngine-Vegetation/wang.toml)。遮挡后端和草丛绘制器单独接入。 |
| `postfx`、`rendergraph`、`srp` | [后处理](../packages/BlackEngine-PostFX/wang.toml)、[渲染图](../packages/BlackEngine-RenderGraph/wang.toml)、[可编程渲染管线](../packages/BlackEngine-SRP/wang.toml)。`srp` 要求 `rendergraph`。 |
| `shader_graph` | [材质节点图](../packages/BlackEngine-ShaderGraph/wang.toml)：校验 JSON DAG，离线发射 WGSL、GLSL 1.20 与 MSL 片元源码。 |
| `dungeon2d`、`desktop_pet` | [地牢生成](../packages/BlackEngine-Dungeon2D/wang.toml) 和 [桌宠核心](../packages/DesktopPetFramework/wang.toml)。桌面窗口与 demo 不在包入口里。 |
| `lipsync`、`live2d` | [音频口型](../packages/BlackEngine-LipSync/wang.toml) 和 [Live2D 配置与参数采样](../packages/BlackEngine-Live2D/wang.toml)。 |
| `ide_common`、`vscode`、`openidea` | [IDE 工具](../tools/ide/wang.toml)，范围为 `tools`。两个 IDE 适配器共用一项 `ide_common`，不随 Player 打包。 |
| `fx` | 仓内 Shader2d，需要 GUI v0.3.3，参见[项目声明](../packages/asset-library/examples/field-guide/wang.toml)。 |
| `skinned_mesh`、`spine`、`emitter` | 依赖完整引擎源码树。蒙皮还需要 GUI v0.4.0，与 `fx` 在同一项目会产生版本冲突。 |

## 如何读结果

- `list` 只显示目录，共 41 个别名、42 行，两个 GUI 标签分别列出。Git 标签及完整提交来自已审核的正式锁。路径包的 `source` 以引擎根目录为基准，`entry` 以包目录为基准。保留目录大小写，例如 `BlackEngine-SRP`。路径包没有填入推测的 Git 标签，也没有独立发布承诺。
- `plan` 对照已有直接声明 `declared` 和间接依赖 `indirect`，给出拟新增的 `add` 与配套的 `required`。新增锁行时 `lockVerified` 为假。缺 Git 缓存仍可预览。缺本地包、重名、自依赖、未知别名、来源或版本冲突、旧锁错误均会失败。
- `verify` 核对所有声明、精确来源、标签、提交、间接锁及多余记录，然后核对缓存。失败返回非零。仅缓存不可用时 `lockVerified` 仍可为真，`cacheVerified` 为假。缓存存在只证明目录、入口、依赖和 Git 来源、分离 HEAD、标签指向符合预期，不检查工作树是否干净，不代表已编译或可以发布。
- [`PlayerPaths()`](../src/tools/OptionalPackages.wang) 从目录中筛出 25 个本地包。对应行的 `playerCandidate` 为真。只有保留模块实际导入的库才计入编译清单。`playerBlock` 记录已知 WBC 阻塞，空值只表示没有登记阻塞。实际构建仍需核对 `wbcComplete`、`blocked` 和真实方法表。

## 工具链与插件下载

`be package` 的预览和核验只读取本地内容。需要按提交下载独立包时，使用[插件下载命令](plugin-downloader.md#如何复验)。`be plugin batch` 和 `be plugin verify` 使用自己的下载清单与收据，不会把它们写入项目的 `wang.lock`。

本轮发布采用已推送的 [Wang 源码提交](https://github.com/neko233-com/wang-mig/commit/7d7f4a07fc5cff40afc58028ca2d2ea3947282f3)。[桌面包](desktop-distribution.md)随附的 Release 编译器来自同一份源码，构建时对本机路径做了脱敏，二进制 SHA-256 为 `889B115949EF5A4DE608BC3AD17C4F1A638FDF79FE5CF24C976093BC6E6C16BA`。核对随包工具时使用这个二进制摘要。下文先前的独立 WBC 测试保留当时的编译器摘要。

M4 上的[插件测试](../tools/test-plugin-downloader.ps1)把客户端 PATH 指向空目录。对本机回环服务提交 3 项，得到 2 个独立库，并发峰值 2，首次共 4 个请求，复用和校验均未新增请求。恢复开发工具路径后，消费工程在 VM 与 native 都输出 `two-packages-46`。该测试不代表公网速度或 Windows、Linux 实机结果。

```powershell
pwsh -NoProfile -File ./tools/test-plugin-downloader.ps1
```

## 只读计划与依赖顺序

```powershell
$plan = & ./tools/be.ps1 package plan templates/sources/demo2d ui tiled mmd | ConvertFrom-Json
$plan.dependencyToml
$plan.lockOrder
$plan.lockCandidate
```

`dependencyToml` 仅给出应增加的直接依赖。已有 `[dependencies]` 时将这些键放在该节末尾，缺少该节时片段包含表头。已声明全部所需别名时返回空字符串。上例为模板目录生成以下相对路径，移动项目后应重新生成。

```toml
mmd = { path = "../../../packages/wang-mmd" }
tiled = { path = "../../../packages/wang-tiled" }
ui = { path = "../../../packages/ui-presets" }
```

`lockCandidate` 是整个候选 Wang v2 锁的文本，供审查。路径包按 Wang 格式只记录别名，路径来自项目声明，不固定本地文件内容。Git 包记录来源、`selector`、标签和完整提交。`lockOrder` 按 Wang 的直接别名字典序遍历，父项后立即访问子项，重复项只记录一次。例如 `camera,input,inventory,tween` 的顺序为 `camera,wjson,input,inventory,tween`。显式请求已间接锁定的 `wjson` 只补直接声明。冲突不输出候选。以上命令不写任何项目文件。

单独请求 `srp` 时，项目声明只出现 `srp`，锁顺序为 `srp,rendergraph`。计划器会核对 SRP 自己的 `rendergraph` 路径是否为 `../BlackEngine-RenderGraph`。若项目另有直接 `import rendergraph;`，请同时请求两个别名。相同规则适用于 `vfx_graph` 与 `vfx`。以单个父包为根跑 `package-graph --portable` 无法包含同级目录，不能当作跨包源代码不可解析的证据。

默认仅在引擎目录树内规划项目。越界项目返回 `outside_scope: project`。缓存优先读取 `WANG_HOME`，未指定时按用户目录下的 `.wang` 查找。缓存位于沙箱外会报告 `outside_scope`，找不到缓存报告 `missing`。如已有项目内缓存，可在独立 PowerShell 进程中指定后复验，命令不会下载缺失版本。

```powershell
$env:WANG_HOME = (Resolve-Path examples/ChronoArena/build/wang-home).Path
pwsh -NoProfile -File ./tools/be.ps1 package verify examples/ChronoArena
pwsh -NoProfile -File ./tools/be.ps1 package verify packages/asset-library/examples/field-guide
```

仅支持这里列出的别名、项目已有的单行 `[package]` 与 `[dependencies]` 写法、双引号字面量、内联 `git + tag` 或 `path` 以及版本 2 锁。依赖路径按项目目录解析。未收录的第三方别名或扩展 TOML 语法会得到诊断。单文件上限 256 KiB。实际命令见 [PackageInspect.wang](../src/tools/PackageInspect.wang)，规则及回归见 [OptionalPackages.wang](../src/tools/OptionalPackages.wang) 和[定向测试](../tests/OptionalPackages.test.wang)。

## 可复验的离线小项目

以下命令仅在新建的受管目录内写测试声明和全新候选锁，退出时释放目录。先在仓库根目录确认兄弟 Wang 编译器可用。测试使用[导入夹具](../tests/fixtures/OptionalPackages.wang.in)和[原创 PMX](../packages/wang-mmd/tests/Fixtures.wang)，不访问第三方模型或网络。

```powershell
$ErrorActionPreference='Stop'
. ./scripts/guard.ps1
$env:WANG_EXE=(Resolve-Path $(if ($IsWindows) {'../wang/target/release/wang.exe'} else {'../wang/target/release/wang'})).Path

$lease=New-BeRunCache
try {
    $p=Join-Path $lease.FullName 'offline probe'
    [void][IO.Directory]::CreateDirectory("$p/src")
    $base=@('[package]','name = "offline-probe"','version = "0.1.0"','entry = "src/Probe.test.wang"','') -join [char]10
    [IO.File]::WriteAllText("$p/wang.toml",$base)
    Copy-Item tests/fixtures/OptionalPackages.wang.in "$p/src/Probe.test.wang"
    Copy-Item packages/wang-mmd/tests/Fixtures.wang "$p/src/Fixtures.wang"
    $plan=& ./tools/be.ps1 package plan $p ui mmd tiled | ConvertFrom-Json
    if (!$plan.ok -or [IO.File]::ReadAllText("$p/wang.toml") -cne $base -or (Test-Path "$p/wang.lock")) { throw 'bad preview' }
    $plan.dependencyToml
    [IO.File]::WriteAllText("$p/wang.toml",$base+$plan.dependencyToml)
    [IO.File]::WriteAllText("$p/wang.lock",$plan.lockCandidate)
    $v=& ./tools/be.ps1 package verify $p | ConvertFrom-Json
    if (!$v.ok -or !$v.cacheVerified -or !$v.lockVerified) { throw $v.error }
    $null=& ./tools/package-graph.ps1 -Path $p -OutFile "$p/graph.json"
    $graph=(Get-Content -Raw "$p/graph.json"|ConvertFrom-Json).graph
    $graph.packages | Select-Object -ExpandProperty name
    $graph.modules.Count
    Invoke-BeProcess $env:WANG_EXE @('check',"$p/src/Probe.test.wang",'--ownership') 45 -SlotWaitSeconds 15
    Invoke-BeProcess $env:WANG_EXE @('test',"$p/src/Probe.test.wang",'--strict','-j','1') 45 -SlotWaitSeconds 15
    Invoke-BeProcess $env:WANG_EXE @('test',"$p/src/Probe.test.wang",'--strict','-j','1','--native') 60 -SlotWaitSeconds 15
    if ([IO.File]::ReadAllText("$p/wang.lock") -cne $plan.lockCandidate) { throw 'changed lock' }
} finally { Close-BeRunCache $lease }
```

本次 macOS 实测的范围如下。

- 计划器通过严格所有权检查，`tests/OptionalPackages.test.wang` 的 VM 和 native 各通过 14 项（2026-12-25 复验）。三个正式锁逐字核对，新增路径包核对清单、入口、依赖和计划回读。[`PlayerPaths()`](../src/tools/OptionalPackages.wang) 从同一目录筛出 [25 个本地候选](player-modules.md#可选库随导入关系裁切)。它只提供候选文件夹。例如 `lib` 的入口为 `Library.wang`，另一个[独立工具](../packages/asset-library/src/PortableAsset.wang)直接引用了相邻的 OBJ 库。
- 临时项目的 `package-graph` 解析 4 包、9 模块，`check --ownership` 通过。VM 和 native 各通过 3 项，分别检查 PMX 三角形和骨骼、Tiled 图层格号及小地图标记。候选锁字节保持不变。
- 另一个临时工程的 `mmd`、`emitter`、`ui` 组合在 VM 和 native 各通过 3 项，含 Canvas 粒子推进和绘制数据读取。官方 `package-graph` 对 `import emitter;` 报 `E_PACKAGE_GRAPH_LOAD`，入口位于包目录外。`engine-tree` 记录显示 `uses_sources_outside_package_root`，应保留完整源码树，不能据此认定独立导出可用。
- [文字动效](../packages/text-animation/README.md)、[本地化](../packages/i18n/README.md) 和 [UI 预设](ui-presets.md) 的独立所有权检查分别从 90、39、90 条降到 0。严格 VM 和 native 各通过 16、12、8 项。动态字体组合另通过 10 项。UI 预览入口清零，`field-guide` 的 8 条剩余诊断来自锁定的 `wang-gui v0.3.3`。
- [Player 暂存和清单](player-modules.md#可选库随导入关系裁切) 实测了 `action_timing` 和 `motion`。中档保留动效，高档移除其唯一调用方后同时移除动效库。缺失 `motion` 锁记录会中止构建。没有自动改写项目依赖。
- 尚未验证全部目录组合、其他宿主、窗口、GPU、独立发布或线上安装。

## 新增 Player 入口的 WBC 验收

`PlayerEntryFiles()` 将 `vendor/目录名` 映射到经核验的相对入口。对旧多源包，空字符串保留原有导入图规则。下表各包只有一个公开入口。`PlayerCompanion(root)` 指定两个包内私有文件。构建和回读清单都要核对导入来源，包内示例、平台宿主、`GrassMesh.wang`、`OcclusionGL.wang` 和编辑器工具不会随之加入。

| 别名 | 允许的入口 |
| --- | --- |
| `desktop_pet` | `DesktopPetFramework/src/DesktopPet.wang` |
| `dungeon2d` | `BlackEngine-Dungeon2D/src/Dungeon2D.wang` |
| `lipsync` | `BlackEngine-LipSync/src/LipSync.wang` |
| `postfx` | `BlackEngine-PostFX/src/PostFX.wang` |
| `vegetation` | `BlackEngine-Vegetation/src/Vegetation.wang` |
| `occlusion` | `BlackEngine-Occlusion/src/Occlusion.wang` |
| `rendergraph` | `BlackEngine-RenderGraph/src/RenderGraph.wang` |
| `vfx` | `vfx/src/Vfx.wang` |
| `apv` | `BlackEngine-APV/src/ProbeVolume.wang` |
| `live2d` | `BlackEngine-Live2D/src/Live2D.wang`，导入同目录的 `Document.wang` |
| `srp` | `BlackEngine-SRP/src/ScriptablePipeline.wang`，依赖 `rendergraph` |
| `vfx_graph` | `BlackEngine-VFXGraph/src/VFXGraph.wang`，导入同目录的 `GraphFile.wang` 并依赖 `vfx` |
| `shader_graph` | `BlackEngine-ShaderGraph/src/ShaderGraph.wang` |

只通过 `srp` 或 `vfx_graph` 引入的相邻库保留在锁内。暂存时按 `indirect` 复制到相邻目录，根清单不会新增它们的直接声明。若工程源码也要使用这些库，需在工程中显式声明对应别名。私有文件只能由指定入口导入。检查器会拒绝错接的相邻库、漏掉的依赖边、工程直接引用私有文件及清单与实际字节码不一致的情况。

在 macOS M4 上使用 `../wang/target/aarch64-apple-darwin/release/wang`，SHA-256 为 `A23B5BD2ADFD997EF7684976E0DD28EB9143214FB8D9B9CE9EF1D41AF8B01B9E`。将 ModuleGarden 复制到受管目录，临时补充 Session 和帧接口，实接 `-PlayerEntry` 与 `PlayerGeometry.wang`。Web 模块计划生成 server 目标 WBC，清单 10 模块、181 个方法、`wbcComplete=true`，暂存目录只有上表前五个 vendor 源文件。宿主 VM 和 native 各运行一个无窗口 Player 用例，核对口型混合、地牢种子、植被视距及桌宠状态。另用 `build-bin --backend vm` 编译运行三库小样本，核对点击判定、植被层级 0→2→2 及口型 0→0.5。未执行浏览器、GPU、安装或网络发布。

同一流程只引入 `occlusion` 和 `rendergraph` 时，清单共 5 个模块、51 个可执行方法、6 个接口声明，`wbcComplete=true`，`Verify` 回读一致。受管测试目录中仅暂存两个获准的库入口。宿主 VM 和 native 用模拟后端执行了 `Queries.Begin/End/Samples` 和 `Renderer.Acquire/Pass/Release`，得到一次有效查询和三次渲染器回调。没有创建图形上下文。

清单的 `declarations` 只在已核验的声明数大于零时出现，保留旧清单字节。读取器对照 WANGMETA、程序表和代码表，检查接收者、参数、返回类型和实际实现。声明数变化时，更新检查返回 `declarations_changed`。缺失实现、外部函数、仅含声明的包均无法通过完整 WBC 验收。调用方仍需提供匹配的运行时对象，详见接口声明核验。

单独引入 `vfx` 时，暂存目录只含 `vendor/vfx/src/Vfx.wang` 这一个库文件。清单 4 个模块、26 个方法，完整 WBC 核验通过，回读 SHA-256 为 `080d486c388bf9596f5c8f3310559282cbec32cb96594fccdd5ce9e2c5d3937e`。宿主 VM 和 native 在第 2 tick 读到 3 个活跃粒子和 1 个待处理发射事件，快照恢复后推进到第 5 tick 还有 2 个活跃粒子。渲染器 `vfx_render` 和图编辑模块 `vfx_graph` 均未随模拟库进入 Player。

下面单独复验导入与裁切。示例沿用 ModuleGarden 的原始游戏接口，无需窗口或平台 SDK。在仓根使用 pwsh，先将 `WANG_EXE` 指向本机所选编译器。移除唯一的 PostFX 导入后保留清单声明，更新检查仍须拒绝把该库重新加到已裁切的 Player。

```powershell
$ErrorActionPreference='Stop'
. ./scripts/guard.ps1
$w=Get-Wang
$lease=New-BeRunCache
try {
    $base=$lease.FullName
    $p="$base/Project"
    Copy-Item examples/ModuleGarden -Destination $p -Recurse
    $pkg='dungeon2d,postfx,desktop_pet,vegetation,lipsync,occlusion,rendergraph,vfx'
    $toml=@('[package]','name = "garden-pkgs"','version = "1.0.0"','entry = "src/gameplay.wang"','') -join [char]10
    [IO.File]::WriteAllText("$p/wang.toml",$toml)
    $plan=& ./tools/be.ps1 package plan $p $pkg | ConvertFrom-Json
    if (!$plan.ok) { throw $plan.error }
    [IO.File]::AppendAllText("$p/wang.toml",$plan.dependencyToml)
    [IO.File]::WriteAllText("$p/wang.lock",$plan.lockCandidate)
    $imports=($pkg.Split(',') | ForEach-Object { 'import '+$_+';' }) -join [char]10
    $original=[IO.File]::ReadAllText("$p/src/gameplay.wang")
    $cli='./tools/build-wanglib.ps1'
    $build=@{WangExe=$w;Action='Build';Source=$p;Platform='web';StripLevel='high';CacheLease=$lease}
    [IO.File]::WriteAllText("$p/src/gameplay.wang",$imports+[char]10+$original)
    $all=& $cli @build -Out "$base/all" | ConvertFrom-Json
    $entry='vendor/BlackEngine-PostFX/src/PostFX.wang'
    if (!$all.wbcComplete -or $all.compiled -cnotcontains $entry -or
        $all.compiled -cnotcontains 'vendor/vfx/src/Vfx.wang') { throw 'Incomplete WBC' }
    $all.compiled
    if ($all.declarations -ne 6) { throw 'Unexpected interface count' }
    $less=$imports.Replace('import postfx;','')
    [IO.File]::WriteAllText("$p/src/gameplay.wang",$less+[char]10+$original)
    $trimmed=& $cli @build -Out "$base/trimmed" | ConvertFrom-Json
    if (!$trimmed.wbcComplete -or $trimmed.compiled -ccontains $entry) { throw 'Unexpected PostFX' }
    try {
        $null=& $cli -WangExe $w -Action CheckUpdate -Source "$base/trimmed" -Candidate "$base/all" -CacheLease $lease
        throw 'Accepted added module'
    } catch {
        if ($_ -notmatch 'module_not_in_player' -or !$_.Exception.Message.Contains($entry)) { throw }
        "Rejected $entry"
    }
} finally { Close-BeRunCache $lease }
```

另一次隔离的 `mmd` Player 验收使用仓内原创 PMX、PMD 小三角，8 个模块、142 个方法、`wbcComplete=true`。实际暂存 `Mmd.wang`、`LegacyName.wang` 和 `Cp932.wang`，宿主 VM 和 native 均读到首点横坐标 -1 和权重 0.75。入口以外的 `Vmd.wang` 单独验证。纯 WBC 样本执行了正负零、次正规数、最大有限值的逐位回读、非有限值拒绝、31 个乱序关键帧及贝塞尔插值。模型和动作的定向测试可用以下命令复验。

```powershell
. ./scripts/guard.ps1
$w=Get-Wang
foreach ($file in 'packages/wang-mmd/tests/Mmd.test.wang','packages/wang-mmd/tests/Vmd.test.wang') {
    Invoke-BeProcess $w @('check',$file,'--ownership') 45
    Invoke-BeProcess $w @('test',$file,'--strict','-j','1') 60
    Invoke-BeProcess $w @('test',$file,'--strict','-j','1','--native') 60
}
```

### 四个依赖 jsonwire 的包

此前在 macOS M4 上使用 Release 编译器 `DDB5D058041CF9B4A0AD36F05790B3DF0F9F921CE8D64C1FB5475DEB7E77829F` 做过四个独立样本。VFXGraph 112/112、SRP 119/119、APV 111/111、Live2D 110/110 个方法通过 WBC 完整性检查，未解析与跳过数均为 0。源码 VM 和各自独立编译的 WBC 程序输出一致。四项均未重现早期 `jsonwire.Scanner.digits` 缺失。它们没有用本轮随包编译器重跑，方法数也不能相加推算共享依赖后的 Player 规模。

```powershell
pwsh -NoProfile -File ./tools/test-package-wbc.ps1
pwsh -NoProfile -File ./tools/test-player-wbc-packages.ps1
```

首条检查 [独立归档与可执行 WBC](player-modules.md#独立包的-wbc-复验)，第二条验证 [Player 依赖和裁剪](player-modules.md#四库进入-player-的实际对照)。后者用工程的四个直接声明得到六条锁记录。`medium` 暂存八个库文件，归档 14 个模块、249 个可执行方法和 3 个接口声明。`high` 去掉唯一导入这些库的 HUD，归档 3 个模块、4 个方法，无库文件。两个档位的 Player 依赖图均与 WBC 清单相符。

缺失 `rendergraph` 锁条目会阻止输出。另一个中档样本显式声明了两个原传递依赖，锁仍为六条，HUD 只使用 APV、RenderGraph、VFX。它能保留这三个库，更新预检拒绝重新加入 SRP。目录与清单的定向测试在宿主 VM 和 native 各通过 5 项，暂存 HUD 各通过 1 项。未测试 GPU、浏览器、平台发布或运行中换装。
