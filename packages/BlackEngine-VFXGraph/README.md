# BlackEngine-VFXGraph

可选 Wang 包。图文件驱动 CPU 粒子，沿用引擎 VFX1 的排队、寿命、容量和稳定顺序。输出可直接交给 `VfxRender.VfxPrepare`。没有 GUI 或 GPU 计算依赖。

```toml
[dependencies]
graph = { path = "../packages/BlackEngine-VFXGraph" }
```

从消费项目目录调整相对路径，保留相邻的 `packages/vfx`。图运行时通过 `import vfx;` 共用 [VFX1 队列](../vfx/src/Vfx.wang)。`package-graph` 解析本包入口得到 2 个包、5 个模块。仓内软件绘制示例另用引擎的 `src/particles/VfxRender.wang` 和 `src/core`。

[VFX1](../vfx/README.md) 使用有序整数索引复用槽位，默认 release 编译器 FB8343 上 21/21 个方法已编入 WBC。图包实测 110/111，仍受内嵌 jsonwire 的 `Scanner.digits` 阻塞。隔离候选 6CEE4E 上 111/111，WBC 实跑 42 粒子哈希 1153008816 与默认 native 一致。默认完整 WBC Player 接入待验。

## 编辑和播放

```wang
import graph;
@Version("1")

@Test
fn Hit(){
    const edit=graph.Edit(graph.Sparks(),2,"count",20);
    Assert(edit.ok);
    const effect=graph.Read(edit.text);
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

## 在项目中预览和提交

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

## 无窗口复验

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
