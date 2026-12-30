# BlackEngine RenderGraph

用 [RenderGraph.wang](src/RenderGraph.wang) 声明一帧中各个 Pass 的输入与输出，得到执行顺序和瞬时纹理槽。编译阶段不依赖图形设备。若希望把定义放在 JSON 文件中，使用同级的 [SRP](../BlackEngine-SRP/README.md)。

## 最小示例

在本包根目录使用相对导入，或将本包加入工程的 `wang.toml` 后导入对应别名。

```wang
import "src/RenderGraph.wang" as graph;
@Version("1")

fn Build()->graph.Plan{
    const g=graph.New();
    Assert(g.Import("source","rgba8",16,8));
    Assert(g.Target("color","rgba8",16,8));
    Assert(g.Pass("Present",true));
    Assert(g.Read("Present","color"));
    Assert(g.Pass("Shade",false));
    Assert(g.Read("Shade","source"));
    Assert(g.Write("Shade","color"));
    const plan=graph.Compile(g,512);
    Assert(plan.ok && plan.order.Join(",")=="Shade,Present");
    return plan;
}
```

`Import` 由宿主提供，只读且不计入瞬时预算。`Target` 声明逻辑目标，修改同一张图时为新版本另起名字。`Export` 将目标保留到执行末尾。`Pass(name,true)` 标记必须执行的外部副作用，例如显示到窗口。至少有一个导出或副作用才能形成有效计划。

- 图最多 256 个资源、128 个 Pass。每个 Pass 最多 32 个读取、8 个写入，不能重复读、覆盖已有写者或原地读写同一张纹理。每边 1 到 16384。具体格式的预算见 `PixelBytes`。
- 先校验全图的读取来源和环路，再从导出与副作用逆向保留必要依赖。同一时刻可执行的 Pass 按声明顺序选择。断开的普通分支不会占用纹理槽。
- 只有格式和宽高相同、使用区间不相交的目标才共享槽。同一个 Pass 正在读的输入不会被它的输出覆盖。`plan.Physical(name)` 为非负槽号、-1 代表导入、-2 代表未分配或未知。用 `AcceptsImport` 核对外部纹理。
- `plan.bytes` 是槽的像素存储预算，`slotCount` 是槽数。[调度测试](tests/Schedule.test.wang)中三个 16×8 RGBA8 目标复用两个槽，1024 字节通过，1023 字节拒绝。

## 执行与释放

要编辑正在使用的图，调用 `graph.NewPipeline()`，每次用新的 Graph 调用 `Apply(g,budgetBytes)`。失败读取 `error`，旧 `plan` 和 `generation` 保留。不要修改已发布的计划。

宿主实现 `Renderer` 的 `Acquire(slot,format,w,h)`、`Pass(plan,index)` 和 `Release(slot)`，再调用 `plan.Execute(renderer)`。开始时按槽号升序获取资源，按 `Operation`、端口与参数执行 Pass。若获取或绘制返回 false，则停止后续操作，在 `executionError` 标明位置。所有已成功获取的槽都会按逆序各释放一次。后端需要自行处理失败时尚未结束的绘制或采样绑定。

[BackBufferGL.wang](src/BackBufferGL.wang) 是可选的桌面 OpenGL 适配器，需显式导入并提供 `Loader.Proc`。它支持 `rgba8`、`rgba16f`，通用计划允许的其他格式须由宿主实现。`Open` 后检查 `ready`，离屏渲染前使用 `PrepareTargets`。绘制前后配对 `BeginTarget` 或 `BeginPair` 与 `EndTarget`，采样前后配对 `Sample` 与 `Restore`。`Release` 归还槽，底层纹理可以跨帧复用。停止使用后在有效上下文中调用 `Dispose`。`Exchange` 只交换匹配槽中的纹理和写入状态。它要求已结束绘制、已解除采样，且结果槽已有内容。

[PresentationGL.wang](src/PresentationGL.wang) 单独管理最终绘制表面。读回前检查 `ReadyForRead`。在 [Tidal Garden](../../examples/TidalGarden/README.md) 中，三个瞬时 RGBA16F 目标和一个独立历史目标共 66355200 字节。图池的 4 次纹理创建和 4 次删除不计最终 RGBA8 表面、深度和驱动分配。

## 复验

在 BlackEngine 仓根用 pwsh 7.7 运行无窗口测试。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
Push-Location ./packages/BlackEngine-RenderGraph
try {
    foreach ($name in @('Schedule','Execute','BackBuffer','Presentation')) {
        $t = "tests/$name.test.wang"
        Invoke-BeProcess $w @('check',$t,'--ownership') 75 -SlotWaitSeconds 30
        Invoke-BeProcess $w @('test',$t,'--strict') 90 -SlotWaitSeconds 30
        Invoke-BeProcess $w @('test',$t,'--strict','--native') 120 -SlotWaitSeconds 30
    }
} finally { Pop-Location }
```

macOS M4，Wang Release `DDB5D058…E77829F`。四个文件严格所有权检查通过。VM 和 native 各通过 13 项，调度 3、执行 5、颜色附件 3、最终表面 2。附件用例显式检查后端缺失。真实 OpenGL 绘制和资源计数来自另一次 Tidal Garden 离屏验收。

## Wang 1.0.11 scoped renderer qualification

Actual official Wang 1.0.11 Apple ARM64, `CWANG=0`, empty PATH. Compiler SHA256
`da1e03b7ec26f5a51114ba8cb23aaad987791f16a361fcdc2c4cd2a0422f9f9b`.
Canonical semantic import-only migration; tests retain their original assertions.
Strict ownership checks zero diagnostics on all admitted graphs. `Schedule, Execute`:
Source VM 8/8, WBC 8/8, native 8/8; no failures, skips or unsupported cases.
Headless pass scheduling and execution only; BackBuffer/Presentation raw GL and visible window execution remain outside this gate. Earlier receipts above are historical, not current full renderer qualification.

WBC raw receipt SHA256:
- `RenderGraph-Execute.wbc.json`: `66657cd07a2f1112e5522b0e3d8924cb6f6d0736152738dd70d7625135185235`
- `RenderGraph-Schedule.wbc.json`: `ef693cbe616a5d7d45a2b2b1fa4141047456c001a6f8c5e4f933c3dd0ffc42d7`
