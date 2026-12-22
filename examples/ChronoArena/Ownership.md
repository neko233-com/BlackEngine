# ChronoArena 严格检查与增量导入

macOS Apple M4，原生 OpenGL 1280×720。本页记录配置、引用行为与回放。[窗口恢复和短帧样本](Acceptance.md)单列。未测实体输入、Windows 或 Linux。

## 正式锁验收记录

默认玩家现用[全身 GLB 角色](FullBody.md)。通用 Animator 的 88 条只读借用写入与 6 条借用逃逸，以及 Timeline 的 25 条诊断均已解决。使用相同 release 编译器和 GUI 锁。其余大模块的所有权状态按各自入口单列。

以下模块数取自接入原创角色飘带之前的验收。后续角色和镜头检查见 [Rig](Rig.md)。

在 macOS M4 使用下节同一 release 编译器和 [wang-gui v0.4.0](https://github.com/neko233-com/wang-gui/tree/v0.4.0)，提交 `d5f037eefcd5cc2ed35bdf85750c167936e8bda3`。Wang 更新后的本例锁 SHA-256 为 `bb4d6963acae56d1caf80b33a8904a57d92ed8794829d8eb37e17f315d19c76c`。依赖由 Get-BeGuiRoot 验证。对 `src/main.wang`、`src/OrbitPlayer.wang`、`tests/OrbitProof.wang` 分别执行默认 `check`，41、36、39 个模块全部返回 `ownership: ok`。

主入口的 12 条归零。GUI 将停靠节点和缓存视图改为经校验的索引，布局轨道、文本行和视口由所属对象管理，提交缓存交换槽位。编辑器也已更新同一标签。GUI 仓单独检查仍有 565 条只读写入，原为 631 条。编辑器主入口的 GUI 来源诊断由 8 条降到 0，编辑器其余依赖与代码仍有 5398 条。以上范围独立计数。

`-Mode acceptance` 返回 0，`automatedPassed=true`，`strictCheck=true`，`strictBuild=true`。编译器与锁前后一致。缺项拒绝后旧资源仍有效，首击 20 点、余 80 HP、停顿 7 tick。原生回放 480 tick，trace=1367817846、hash=28441775。窗口焦点、映射手柄恢复、合成帧验证通过。本轮未检测到可用光敏分析器，未验证合规。

独立的 [SharedReference](tests/SharedReference.test.wang) 严格测试在该 release 编译器上 VM 2/2、native 0/2。持有原 owner 时，读取 List 内克隆后强引用为 1，预期 2。清空后为 2，预期 1。该运行时问题仍需修复，已通过的入口没有依赖这两种行为。

## 使用旧版 GUI 时的中间对照

本次检查使用 `Get-Wang` 选择的 `../wang/target/release/wang`，SHA-256 为 `96AA75966902E8D2740D054AD59CCB0F0FAB4C215EAEA25513309C7978DFB95C`。GUI 仍锁定 v0.3.3，项目锁 SHA-256 为 `0F785D80A5DF5C3DA6CB89658DA6F7295F4AF19E3A305BBEBEE179E30078C8F2`。在此组合下，`wang check src/main.wang` 检查 41 个模块，退出码 1。原 12 条 `E_BORROW_ESCAPE` 中消除 4 条，剩余 8 条均来自该版 GUI，位置见下方历史调用路径。

| 原诊断 | 新接口与验证 |
| --- | --- |
| Actions 两条 | `RouterPush(router, name)` 创建由路由器持有的表，返回索引。`MapBind` 保存独立配置并返回动作内的索引。倍率更新走 `MapSetBindingScale`。见[输入迁移示例](../../docs/input-actions.md)。 |
| FixedTick 一条 | `InterpolatorNew` 持有快照副本。复用源缓冲的渲染循环可用 `InterpolatePair` 在本次采样中借用端点。见[插值迁移示例](../../docs/fixed-tick.md#迁移共享快照)。 |
| 内嵌 PNG 一条 | 新编译器内的 `verified_idat` 返回布局数据。`decode_rgba8` 在单个 IDAT 时直接读取输入窗口，多个 IDAT 时合并为独立缓冲。两种布局及完整性拒绝用例均通过。 |

两个引擎模块和标准库 PNG 测试入口的独立 `check` 均报告 `ownership: ok`。VM 与 native 严格测试各通过 InputActions 11 项、FixedTick 插值 2 项、PNG 解码 2 项，插值哈希均为 `729289364`。本例原生玩家从项目目录使用同一编译器和锁构建，`--replay` 实测 240 帧、480 tick、trace=1367817846、hash=28441775、丢步 0。这里只复验受影响的路径，完整验收历史见下节。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
$png = '../wang/crates/wang-core/stdlib/tests/Png.test.wang'
foreach ($path in 'src/input/Actions.wang','src/render/FixedTick.wang',$png) {
    Invoke-BeProcess $w @('check',$path) 45
}
foreach ($argsForSuite in @(
    @('test','tests/InputActions.test.wang'),
    @('test','tests/FixedTick.test.wang','Interp'),
    @('test',$png,'decode_stored')
)) {
    $suite = $argsForSuite + @('--strict','-j','1','-v')
    Invoke-BeProcess $w $suite 60
    Invoke-BeProcess $w ($suite + '--native') 90
}
```

## Desktop 直接启动

先前的挂起发生在 PowerShell 子进程启动 Wang 前，退出码 137 来自手动停止，未见系统拒绝访问。见[原生庭院记录](Orbit.md)。本次用 guard 分别从仓根、项目目录、Desktop 启动 PowerShell 7.7.1，三次均正常退出。从 Desktop 用脚本绝对路径执行 `-Mode pad-replay`，VM 与 native 各通过 8 项，混合回放的 480 tick 摘要与原生玩家相同。旧挂起原因仍未确定。

脚本进入自身所在的项目目录，编译、纹理读取和截图写入均使用该目录。从仓根执行下列命令可分别检查 1280×720 与 3840×2160，或复验原来的 1280×720 与 960×720。其他目录请将 `-File` 参数换成脚本绝对路径。运行失败时保留原始错误，并检查报告中的 `phase`、`cwd` 与 `project`。

```powershell
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode demo3d-quality
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode demo3d-proof
```

## 可复验入口

从 BlackEngine 根目录运行。需要已核验的本地 GUI 缓存和可打开原生窗口的桌面。

```powershell
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode acceptance
```

标准输出是一行 JSON。自动项有失败时进程返回非零，不能忽略退出码。命令先执行默认 `wang check src/main.wang`，再独立使用正常的 `build-bin --backend native --no-plugins` 编译同一个入口。严格检查失败也会继续采集其余证据。构建、资源副本及日志仅留在带租约的临时目录，退出时释放。不会覆盖现有 build/bin、编辑源资产或更新依赖。

下表保留修复前的完整验收结果，当时退出码为 1。

| 自动项 | M4、1280×720 原生实测 |
| --- | --- |
| strictCheck / nativeBuild / strictBuild | false / true / false。严格构建要求检查、编译均通过，且前后编译器与锁摘要一致。|
| rollback / firstHit | true / true。临时副本移除 oni-impact 后，走同一 import-combat 校验，报告缺项。WAL1 摘要保持 `894f7c5fa8c5f1c27087f470f08096717f7b7b821cb49d0558766907b476f0d9`。原生玩家第 154 tick 剩 80 HP，停顿 7 tick。|
| replay480 | true。相同原生二进制执行 --replay，hash=28441775，trace=1367817846，丢步为零。|
| focusAndMappedReconnect | true。独立 AppKit 测试程序切换两个原生窗口，模拟控制器断开与重连。480 个状态与原回放相符。|
| modeRead / hostSample / sameOutputMode | true / true / true。窗口所在屏幕为 1920×1080、标称 60 Hz。主机返回间隔不能证明屏幕刷新。|
| finalComposite / photosensitivityAnalysis | true / measured。两个 72 帧序列完成本地分析，合规未验证。见[后端、合成帧与数值记录](Output.md)。|
| automatedPassed | false。严格入口仍失败，未更改编译器和依赖锁。|

rollback 验证候选被拒后旧索引仍可用，未模拟文件写入中断。自动结果不涵盖实体键盘或手柄、输入到显示延迟、持续 120 Hz，也不代表其他平台通过。报告将 physicalInput、displayLatency、sustained120Hz 固定标为 unverified。验收判定见 [Acceptance.wang](tools/Acceptance.wang)，反例见 [Acceptance.test.wang](tests/Acceptance.test.wang)。

## 单步排查

在 BlackEngine 根目录执行。需要本例已验证的 GUI 缓存。只改 [战斗配置](EnemyData.md) 后可单独执行 import-combat。该命令不启动玩家，不判定代码是否过期，也不修改背景。代码、编译器、锁或其他资源变更仍需重新 build。

```powershell
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode build
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode import-combat
```

从已经导入的目录直接复验首次受击和历史回放，避免重复编译。

```powershell
. ./scripts/guard.ps1
Push-Location ./examples/ChronoArena/build/bin
try {
    $exe = if ($IsWindows) { 'chrono-arena.exe' } else { 'chrono-arena' }
    Invoke-BeProcess (Join-Path $PWD $exe) @('--enemy-probe') 25
    Invoke-BeProcess (Join-Path $PWD $exe) @('--replay') 30
} finally { Pop-Location }
```

## 历史所有权对照

当时 `Get-Wang` 解析到 `../wang/target/release/wang`，SHA-256 为 `03B13B7FCE14AA8DCB885F1DD7283398A343373BAD7E7C9A5BE1E27047709071`。项目锁 SHA-256 为 `0F785D80A5DF5C3DA6CB89658DA6F7295F4AF19E3A305BBEBEE179E30078C8F2`，GUI v0.3.3 固定在 `272c580254fddfc210600609ddd042a1499f6961`。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
$homeBefore = $env:WANG_HOME
Push-Location ./examples/ChronoArena
try {
    $env:WANG_HOME = Join-Path $PWD 'build/wang-home'
    Invoke-BeProcess $w @('check','src/main.wang') 45
} finally {
    Pop-Location
    $env:WANG_HOME = $homeBefore
}
```

示例尚未纳入本地 HEAD。对照在同一临时项目复原接入前的 main 与 Combat，保持其他源码、依赖锁、GUI 缓存和命令一致。此基线只代表移除本次战斗数据接入的对照，不代表历史提交。

| 入口 | 模块数 | E_BORROW_ESCAPE | 结果 |
| --- | ---: | ---: | --- |
| 接入前对照 | 33 | 12 | 失败 |
| 直接依赖 DataAsset | 36 | 14 | 失败 |
| 共享 DataAssetYaml 后 | 36 | 12 | 失败，路径与行列同对照 |

原 14 条中返回借用 9 条，容器存储 4 条，字段存储 1 条。下表列出各自的位置与阻塞。

| 来源 | 位置 | 需要的语义 |
| --- | --- | --- |
| 本仓资产数据库，2 条 | `src/scene/DataAsset.wang` 原 414、496，现 119、339 | 注册时保留调用方对象，DbAsset 返回活引用。单独检查仍失败。 |
| 本仓输入，2 条 | `src/input/Actions.wang` 71、175（原 169） | 绑定和路由表需要双向共享修改。见 RouterAndCallerShareLiveMapAndBinding。 |
| 本仓插值，1 条 | `src/render/FixedTick.wang` 327（原 293） | 成功和失败的插值器都持有调用者快照。见 InterpolatorRetainsLiveSnapshotPair。 |
| 锁定 GUI，8 条 | GUI 的 `src/dock.wang` 36、54、164，`src/viewport.wang` 89，`src/retained.wang` 75、180，`src/tracks.wang` 37，`src/text_flow.wang` 81 | 依赖库需处理节点、作用域和文本返回，命令缓冲交换与轨道存储。 |
| 编译器内嵌 PNG，1 条 | `<wang-stdlib>/png.wang` 302 | Idat 返回输入流切片，需要标准库声明可用的所有权边界。 |

单独对 `src/scene/DataAsset.wang` 运行 check，改动前有 22 条 E_BORROW_WRITE、2 条 E_BORROW_ESCAPE。将写入移入对象方法后写入诊断为零。数据库的两条活引用逃逸仍在。直接复制会破坏注册者或读取者对重载的观察。需要正式编译器支持可验证的共享持有与返回，并先通过 [List 共享引用的 native 回归](Verification.md)。本轮保留数据库 API。

`src/agent/DataCommand.wang`、`examples/ChronoArena/src/EnemyAsset.wang`、`tests/DataAssetYaml.test.wang` 分别通过 check。针对 DataAsset、DataAssetYaml、DataCommand、EnemyAsset 的 `test <file> --strict -j 1 -v` 和追加 `--native` 各通过 9、2、8、4 项。两种模式分别共 23 项。测试成功不能抵扣入口检查失败。

## 修复前严格入口的 12 条诊断与调用路径

接入 Session 与 Pad 时，普通玩家检查覆盖 39 个模块。编译器和锁摘要与原基线相同。下表的 12 个位置当时未变，没有 Session、Pad 或玩家入口新增诊断。

下列路径根据源码及锁定缓存核对。入口检查覆盖整个导入图。12 条中 8 条为返回借用、3 条为容器保存借用、1 条为字段保存借用。数据库的两条独立诊断不在本次玩家入口中。

| 位置 | 保存或返回的对象 | 普通玩家路径 |
| --- | --- | --- |
| [Actions](../../src/input/Actions.wang) 71 | ActionState.Attach 保存调用方的 Binding | [Session](src/Session.wang) 创建 [Input](src/Input.wang) 的 Controls，Bind 走 MapBindKey → AddKey，直接在动作内构造绑定。公开 MapBind 仍可共享外部绑定。 |
| Actions 175 | ActionRouter.Push 保存 ActionMap | 键盘和映射手柄读取各自的 map，无 RouterPush 调用。 |
| [FixedTick](../../src/render/FixedTick.wang) 327 | InterpolatorNew 保留两份活快照 | main 使用 FixedStepper，[Arena](src/Arena.wang) 直接调用 LerpQ。两处均不构造 Interpolator。 |
| GUI viewport 89 | current 返回视口栈中的 Scope | main → gui.present → vp.current(v.views).active。普通窗口呈现调用此处。 |
| GUI dock 36、54、164 | node、acquire、extract 返回已有、复用或解链的 Node | gui 模块导入 dock，未见普通玩家调用。 |
| GUI retained 75、180 | node 返回活 Node，commit 交换命令列表与 scratch | 普通 HUD 经 gui.label → gpu.label，不走保留模式节点。 |
| GUI tracks 37、text_flow 81 | add 保存 Track，next_line 返回复用的 Line | gui 导入这两个模块，未见普通玩家调用。 |
| 内嵌 png 302 | ready_idat 返回携带输入字节流的 Idat | [Capture](src/Capture.wang) 导入 png，保存截图只调用编码。Dusk.png 经 gui.texture_for 和 mac_png 交给 CoreGraphics 解码。 |

三处本仓旧接口都允许调用方保留双向可见的对象。新接口已改变该语义，迁移方法见页首。关于 List.Get / Clear 只沿用[既有最小证据](Verification.md)，不能由此推断普通字段也有相同的 native 故障。

## 接入 Session 前的增量用例

VM 与 native 各通过 [InputActions](../../tests/InputActions.test.wang) 11 项、[FixedTick](../../tests/FixedTick.test.wang) 15 项、[PadReplay](tests/PadReplay.test.wang) 6 项、验收判定 3 项。固定步长新增 6 个 int64 边界用例，修复前两端均失败。修复后正常 trace=1836825504，插值哈希 729289364。见 [步进器极值处理](../../docs/fixed-tick.md)。在副本重验了 20 / 7 → 37 / 11 → 20 / 7，恢复时复用 2 个对象。

本轮在临时项目副本运行，使用本仓引擎、已核验的 GUI 缓存与默认 release 编译器。比对了 23 个项目输入的摘要，包括 src、清单、锁、启动脚本、校验器与资源目录。复验时按改动选择下列文件。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
foreach ($file in 'tests/InputActions.test.wang','tests/FixedTick.test.wang','examples/ChronoArena/tests/Acceptance.test.wang') {
    $suite = @('test',$file,'--strict','-j','1','-v')
    Invoke-BeProcess $w $suite 60
    Invoke-BeProcess $w ($suite + '--native') 90
}
pwsh -NoProfile -File ./examples/ChronoArena/run.ps1 -Mode pad-replay
```

## 历史记录：两份配置的复验

同一编译器与锁下，PreviewCombat 的 check 通过。玩家入口 37 个模块仍有 12 条所有权诊断，位置与下述单资产基线一致。两份配置一起预览后再应用，未改动时复用两个对象。详见 [批次证据](EnemyData.md)。当前流程增加了临时导入与 Wang 校验，旧耗时不适用。

## 单资产阶段的 WAL1 复用证据

同一临时项目和原生可执行文件，单条记录 144 字节。耗时为外层 guard 启动 pwsh 到命令退出的毫秒数，每行一次，含进程开销。构建和仅导入的工作量不同，不据此推断编译提速。

| 命令与状态 | copied | reused | 索引变化 | ms |
| --- | ---: | ---: | --- | ---: |
| build，首次导入 | 1 | 0 | 是 | 1678 |
| build，未改动 | 0 | 1 | 否 | 1612 |
| import-combat，未改动 | 0 | 1 | 否 | 865 |
| import-combat，再次未改动 | 0 | 1 | 否 | 785 |
| 20 改为 37 | 1 | 0 | 是 | 777 |
| 改名和移动 | 0 | 1 | 否 | 866 |
| 37 恢复为 20 | 0 | 1 | 是 | 831 |

仅导入期间可执行文件 SHA-256、修改时间与 Dusk.png 修改时间均未变。未改动及改名后索引修改时间未变。原生玩家第 154 tick 依次剩余 80、63、63 HP。改名后执行 480 tick 回放，hash 为 28441775，trace 为 1367817846。

缓存对象损坏时拒绝导入。删除包内对象后无参数玩家在开窗前报出 combat/oni 与路径，退出码 1。重新导入仅补回缺失对象。缺失 GUID 时导入失败，原索引未变。缺少构建目录的项目清单时提示先 build。

**自动二进制缓存仍阻塞。** 正式 `package-graph src/main.wang` 返回 7 个 E_CHECK_SESSION_NONLOCAL（Git GUI）及 7 个 E_PACKAGE_GRAPH_LOAD（包外的 Anime3d、Wmath、FixedTick 两处、Library、DataAssetYaml、Actions）。现有构建缓存拿不到完整依赖图。只复用 WAL1 校验过的对象，未改锁、未放宽依赖图检查。

## 共用 HandCanvas 焦点模块时的历史结果

共用 [AppKitFocus](../input/AppKitFocus.wang) 后，玩家入口共 37 个模块，仍有上述 12 条逃逸。正式 package-graph 的 E_CHECK_SESSION_NONLOCAL 仍为 7 条，E_PACKAGE_GRAPH_LOAD 增至 8 条。新增的包外导入是焦点采样模块。没有更改锁或放宽缓存检查。

Apple M4 上 [InputMacProbe](tests/InputMacProbe.wang) 通过 11 个进程内 AppKit 按键和双窗口焦点切换。PadReplay 的 VM 与 native 各 6 项通过，混合输入回放保持 480 tick、trace 1367817846、hash 28441775。未使用实体手柄。
