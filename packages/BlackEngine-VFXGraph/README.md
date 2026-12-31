# BlackEngine-VFXGraph

可选 Wang 包。图文件驱动 CPU 粒子，沿用引擎 VFX1 的排队、寿命、容量和稳定顺序。输出为纯 CPU packed stream；历史 `VfxRender.VfxPrepare` 接入另行验收，当前不声明实际绘制。没有 GUI 或 GPU 计算依赖。

本包自身已验收的准确下层依赖描述（上层独立消费安装已实际通过）：

```toml
[dependencies]
GameVfx = { git_package = { origin = "https://github.com/neko233-com/BlackEngine", tag = "vfx-fixed-tick-v0.1.0", subdir = "packages/vfx" } }
```

当前图运行时通过 `GameVfx` 使用准确不可变 [VFX1 队列](https://github.com/neko233-com/BlackEngine/releases/tag/vfx-fixed-tick-v0.1.0) Git 子目录与官方 v3 锁，而非相邻目录。当前独立命名安装已实际通过；仓内软件绘制示例另用引擎的 `src/particles/VfxRender.wang` 和 `src/core`，本阶段明确未迁移、未运行。

[VFX1](../vfx/README.md) 使用有序整数索引复用槽位，默认 release 编译器 FB8343 上 21/21 个方法已编入 WBC。图包实测 110/111，仍受内嵌 jsonwire 的 `Scanner.digits` 阻塞。隔离候选 6CEE4E 上 111/111，WBC 实跑 42 粒子哈希 1153008816 与默认 native 一致。默认完整 WBC Player 接入待验。

## 编辑和播放（上层命名独立安装已实际通过）

```wang
import GameVfxGraph;
@Version("1")

@Test
fn Hit(){
    const edit=GameVfxGraph.Edit(GameVfxGraph.Sparks(),2,"count",20);
    Assert(edit.ok);
    const effect=GameVfxGraph.Read(edit.text);
    Assert(effect.ok && effect.Send("Hit",1,1,0,0,0));
    Assert(effect.Step(12) && effect.Draw(1000));
    AssertEq(effect.Active(),20);
    AssertEq(effect.stream.Len(),140);
}
```

`Sparks()` 返回可直接存成 JSON 的原创示例。根对象包含 `format="be.vfxgraph/1"`、`space`（canvas 或 world）、`capacity`（1..4096）、`seed`（1..2147483646）与 `nodes`。文件上限 64 KiB，5..63 个节点，全部使用唯一整数 `id`（1..63）和 `kind`。除 Output 外每个节点还须用 `next` 指向下一个节点。多个事件可以共享后续节点。

| kind | 其他字段 | 作用 |
|---|---|---|
| Event | name | 名称唯一，最长 64 字符 |
| Spawn | count | 每次发射 1..4096，按可用容量裁切 |
| Initialize | life、lift、spread | 寿命 1..3600 tick，初始向上速度与离散范围各 0..1000 |
| Update | gravity | 每 tick 向下加速度 0..128 |
| Output | size、color、endColor | 初始直径 1..10000，起止 RGB24 各 0..16777215，颜色线性过渡，透明度和直径随寿命衰减 |

`Edit(raw,id,field,value)` 可修改节点已有的整数参数或边，校验失败返回原文和错误。事件名称、图级参数和新增节点可直接改 JSON 并重读。`Reload(raw)` 失败只更新错误，原播放、已排队事件与输出保留。成功替换从 tick 0 重启。无效图、未知字段、重复键、缺引用、环、类型错序和不可达节点均拒绝。

- `Send(name,tick,sequence,x,y,z)` 接受未来 1..64 tick，序号 1..1562499。同 tick 按序号再按事件节点 ID 升序，同事件同 tick 同序号拒绝。最多 512 个待发事件，位置每轴绝对值不超过 10 亿。
- `Step(ticks)` 接受 0..4096 整数步，总 tick 不超过 1 亿。位置和直径以千分之一世界单位计，速度和加速度以 tick 为基准。过期后再分配粒子。`Hash()` 按有效参数和已提交状态计算，绘制与待发包不改变当前哈希。
- `Draw(alpha)` 接受 0..1000，在相邻整步间插值。读取复用的 `stream` 直至下一次绘制或成功替换，每粒依次是空间、x、y、z、直径、RGB24、透明度。world 用 0 和向上的 Y，canvas 用 1 和向下的 Y，锚点相对值为 100 像素每世界单位，z 置 0。

## 历史项目 CLI 参考（当前 CLI Main 未运行）

在项目的 `assets/` 下放置 UTF-8 无 BOM 的 `*.vfxgraph.json`。命令沿用 `be asset resolve` 的唯一 GUID 规则。项目有缺失的 `.meta` 时会提示单独初始化，预览和提交都不会帮你创建。示例从引擎根目录操作已有的 Hit 图。

```powershell
$project = '../MyGame'
$file = 'assets/Hit.vfxgraph.json'
$be = './tools/be.ps1'
& $be asset vfx $project $file
$edit = @('--event','Hit','--ticks','12','--set','2','count','20')
$plan = & $be asset vfx $project $file @edit | ConvertFrom-Json
$plan.before, $plan.after
# 确认后再提交同一编辑
& $be asset vfx $project $file @edit --apply --expect $plan.sha256
& $be asset vfx $project $file --event Hit --ticks 12
```

`--set ID FIELD VALUE` 一次编辑一个已有整数参数或边。省略事件时选文档中首个 Event，在 tick 1 以序号 1 和原点位置发送一次，默认推进 12 tick，支持 1..4096。按图中种子运行并读取 `Draw(1000)`。报告中的 `sha256` 是编辑前原始字节摘要，`candidateSha256` 是预期结果摘要，`before/after` 分别包含存活粒子数、绘制流标量数和模拟哈希。修改后的 JSON 可能重新排版；同值编辑保留原字节。

原生 Wang 工具仅从项目根读取图数据。提交需要成对的 `--apply --expect SHA256`，宿主取得项目短时写锁，再次解析 GUID、校验原始字节并复用同目录原子替换。外部编辑器不参与此锁，避免并发写入。不是运行中实例热重载。

## 历史工具链复验（含未迁移 linked renderer）

在 BlackEngine 根目录运行，采用兄弟 Wang 本机编译器。示例只在内存绘制 192×144 参考帧，不测窗口帧时间。

```powershell
. ./scripts/guard.ps1
$compiler=Get-Wang
$root="packages/BlackEngine-VFXGraph"
Invoke-BeProcess $compiler @("package-graph",$root,"--json") 45
foreach($entry in @("$root/tests/Graph.test.wang","$root/tests/Asset.test.wang","$root/tests/Replay.test.wang","tests/vfx-render/Render.test.wang")){
    Invoke-BeProcess $compiler @("check",$entry,"--ownership") 60
    Invoke-BeProcess $compiler @("test",$entry,"--strict","-j","1") 75
    Invoke-BeProcess $compiler @("test",$entry,"--strict","--native","-j","1") 75
}
Invoke-BeProcess $compiler @("run","$root/examples/Replay.wang") 75
pwsh -NoProfile -File ./tools/test-stage-vfx.ps1
pwsh -NoProfile -File ./tools/test-vfx-graph.ps1
```

本机 macOS 的 VM/native 各通过图测试 5 项、图到软件渲染 1 项、既有渲染测试 4 项。第 12 tick 状态哈希 1153008816，42 粒，42 个可见矩形，含重叠的 1410 个片元，像素哈希 1167431327337758。未验证 GPU 粒子模拟、节点编辑器、Windows 或 Linux 宿主。

[暂存测试](../../tools/test-stage-vfx.ps1) 在临时消费项目中解析 3 个包，实际编译并运行 native 入口，复核 42 粒和同一状态哈希。另用最小 gameplay 输入检查启用粒子后的 Player 发射器、停用时省略依赖、冲突源拒绝覆盖。未制作发行包。

[项目命令测试](../../tools/test-vfx-graph.ps1) 在本机 macOS 临时中文目录实测。Hit、种子 739、第 12 tick 的 42 粒修改为 20 粒，模拟哈希从 1153008816 变为 1611843401。预览、提交与回读一致，GUID 不变，11 个拒绝用例包含旧摘要、坏图、无效边、错误路径、符号链接与硬链接。独立资产测试严格 VM/native 各 3 项通过。

## 当前 isolated CPU 源码验收 / Current isolated CPU model scope

官方 Wang1.0.11 CWANG=0、BlackEngine >=0.5.0。准确独立 `GameVfx` 依赖 `vfx-fixed-tick-v0.1.0` commit `93145353d650a6f4b8ae1f3e0c19fcf71b58f543`，官方实际生成 v3 lock `17270623c6f4615532c5d6e3e4a6e4eb664e14fce156c30c1720e0757507672b`。Linux x64 developer scratch 原 Graph5 各 Source/WBC/native 通过，strict119/5；原 Asset3 初次 Source build 拒绝（误选三个嵌套 `.graph` 字段），仅恢复三处原字段；第二次直接文件 strict 因 Git package scope 拒绝，零运行；最后 ordinary-project 临时 entry 校验后完整恢复 manifest 和相同 lock，strict130/7，原 Asset3 各 Source/WBC/native 通过。合计原8个各三种模式24次实际，不重复 Graph；[原 Graph actual](https://github.com/neko233-com/BlackEngine/actions/runs/52873120322)，[直接文件检查拒绝](https://github.com/neko233-com/BlackEngine/actions/runs/52873668689)，[仅受影响 Asset final actual](https://github.com/neko233-com/BlackEngine/actions/runs/52874401350)，最终凭证 `9901de391c480dad513b26438dc8d19723cfd4f88f023cbc684f7b262a0fcad9`。六次官方 E_REFACTOR_GRAPH 拒绝记录保留；最终仅76个准确外部/局部 import declaration或 module-qualifier 字节区间（外部9，局部67），恢复的字段不是导入别名，原业务断言、Unicode字面量/注释及未迁移文件保留。`Asset.Evaluate` 原内联 JSON/哈希/事务回读只在模型内验收，不执行 CLI Main、文件提交、Replay、真实渲染、GPU、显示或设备。独立 Linux x64 命名 `GameVfxGraph` + 不可变 `GameVfx` branch-installed strict120/6 及不同 count2 模型 Source marker 实际通过（[run52875181465](https://github.com/neko233-com/BlackEngine/actions/runs/52875181465)，v3 lock `bda73ccbbdf212426c71e39adbc2f80c0d69652025f3721cf2ea59c20b7bfbd5`）；同一准确源码 [vfxgraph-cpu-v0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/vfxgraph-cpu-v0.1.0) 不可变独立冻结，非另一次 tag 安装运行。
