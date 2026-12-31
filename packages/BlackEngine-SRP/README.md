# BlackEngine SRP

[ScriptablePipeline.wang](src/ScriptablePipeline.wang) 用 JSON 选择宿主注册过的渲染操作，并通过 [RenderGraph](../BlackEngine-RenderGraph/README.md) 调度。宿主实现实际绘制、着色器和纹理绑定。配置不会加载插件或执行外部代码。当前独立包通过 `GameRenderGraph` 使用准确不可变 `rendergraph-v0.1.0` 子目录 Git 依赖与官方 v3 锁，不再依赖兄弟目录。

## 从一个半分辨率目标开始

```json
{
  "format":"blackengine.srp/1",
  "textures":[
    {"name":"old","format":"rgba8","import":true},
    {"name":"hdr","format":"rgba16f","scale":2}
  ],
  "passes":[
    {"name":"Grade","kind":"Ink","reads":["hdr"],"effect":true,"params":[0.25,2.5]},
    {"name":"Half","kind":"Bloom","reads":["old"],"writes":["hdr"]}
  ]
}
```

对应的[自定义渲染器测试](tests/Scriptable.test.wang)通过 `ScriptablePipelineModel.New()` 创建实例，注册 `Ink` 和 `Bloom`，再调用 `p.Apply(text,17,9,360)`。`Half` 先写入 9×5 的半分辨率目标，占 360 字节。`Grade` 随后读取它并产生外部副作用。这里的名称只是测试宿主定义的操作，实际项目需自行实现。

| 字段 | 含义 |
| --- | --- |
| `textures` | 最多 256 个。`name` 和 `format` 必填。`scale` 是 1、2 或 4 的除数，每边向上取整。`import` 表示宿主只读输入，`export` 保留图内结果，不能同时开启。 |
| `passes` | 1 至 128 个。`name` 标识实例，`kind` 标识已注册的操作。`reads`、`writes` 数组的顺序就是端口顺序，分别最多 32 和 8 个。`effect` 为 true 时即使没有输出也保留。 |
| `params` | 每个操作最多 4 个数，绝对值不超过 1000000。具体含义与更严格的取值范围由宿主检查。 |

通用解析器最多接受 131072 字节，拒绝重复字段、未知字段和未注册的操作。`Apply` 的宽高范围为 1 至 16384，最后一项是图内纹理字节预算。相同源码、尺寸和足够的预算可复用旧计划，`revision` 不增加。`Resize` 重新应用当前源码。配置无效或预算不够时读取 `p.error`，原计划与尺寸仍可用。不要在 `Render` 期间应用配置。

调用 `p.Render(renderer)` 时，`renderer` 实现 `GameRenderGraph.Renderer`。在 `Pass(plan,index)` 里读 `Operation`、`ParameterCount`、`Parameter` 和各端口槽号，再提交宿主命令。执行失败查看 `p.plan.executionError`。若宿主有额外的端口或格式要求，先在独立候选中编译和检查，再替换活动实例。

## 历史工程参考（此阶段未运行）

[Tidal Garden](../../examples/TidalGarden/README.md) 只接受 `Reef → SpatialTemporal → Display` 的有效连接和全尺寸 RGBA16F 目标，额外限制输入配置为 64 KiB。该历史示例提供配置、宿主渲染器和固定帧对照；本阶段未验收示例或渲染器。这里的半分辨率测试配置不适用于这个宿主。

## 历史工具链复验（以下记录保留）

在 BlackEngine 仓根用 pwsh 7.7 运行无窗口测试。

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
Push-Location ./packages/BlackEngine-SRP
try {
    foreach ($name in @('Scriptable')) {
        $t = "tests/$name.test.wang"
        Invoke-BeProcess $w @('check',$t,'--ownership') 75 -SlotWaitSeconds 30
        Invoke-BeProcess $w @('test',$t,'--strict') 90 -SlotWaitSeconds 30
        Invoke-BeProcess $w @('test',$t,'--strict','--native') 120 -SlotWaitSeconds 30
    }
} finally { Pop-Location }
```

macOS M4，Wang Release `DDB5D058…E77829F`。`Scriptable.test.wang` 严格所有权检查通过，VM 与 native 各通过 2 项，覆盖自定义调度、尺寸与预算、无效编辑后保留原计划。

## 当前纯调度源码验收 / Current scheduling model scope

官方 Wang1.0.11 CWANG=0、BlackEngine >=0.5.0。独立 Linux x64 开发者 scratch 使用不可变 `rendergraph-v0.1.0` `bbf0a044d79efae27a9ee8a3a1170c95be8c83d3` 实际生成 v3 锁 `5b81f222d10bc0939912d3c353ca36b2b527b3a8faa8c8b4291f02e88b06117f`；strict126函数/4模块，原两个调度/事务回滚用例各通过 Source/WBC/native（6次），[run52869573176](https://github.com/neko233-com/BlackEngine/actions/runs/52869573176)，凭证 `e2b36c878a3b9165495d1fc4fe567611f02e116a23e42a3e6c38b8aac0d74fb6`。四个导入精确20处，仅外部依赖14处和经两次官方 `E_REFACTOR_GRAPH` 拒绝后批准的受保护局部6处；原业务逻辑、测试断言、字符串/注释完全保留。官方实际锁不手工构造。独立 Linux x64 命名 `GameSrp` + 不可变 `GameRenderGraph` branch-installed strict128函数/5模块以及合成调度 Source marker 实际通过（[run52870386142](https://github.com/neko233-com/BlackEngine/actions/runs/52870386142)，v3 lock `1e6a5edeb21fc6b0192d4b44d47f067101a29cd58229de56e08df4565b4ae3fd`）；同一准确源码 [srp-scheduling-v0.1.0](https://github.com/neko233-com/BlackEngine/releases/tag/srp-scheduling-v0.1.0) 不可变独立冻结，并非另一次 tag 运行。无实际绘图、GPU、显示、TidalGarden、GL 或物理设备验收。
