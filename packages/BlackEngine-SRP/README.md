# BlackEngine SRP

[ScriptablePipeline.wang](src/ScriptablePipeline.wang) 用 JSON 选择宿主注册过的渲染操作，并通过 [RenderGraph](../BlackEngine-RenderGraph/README.md) 调度。宿主实现实际绘制、着色器和纹理绑定。配置不会加载插件或执行外部代码。使用相对路径依赖时保持两个包同级。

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

对应的[自定义渲染器测试](tests/Scriptable.test.wang)通过 `srp.New()` 创建实例，注册 `Ink` 和 `Bloom`，再调用 `p.Apply(text,17,9,360)`。`Half` 先写入 9×5 的半分辨率目标，占 360 字节。`Grade` 随后读取它并产生外部副作用。这里的名称只是测试宿主定义的操作，实际项目需自行实现。

| 字段 | 含义 |
| --- | --- |
| `textures` | 最多 256 个。`name` 和 `format` 必填。`scale` 是 1、2 或 4 的除数，每边向上取整。`import` 表示宿主只读输入，`export` 保留图内结果，不能同时开启。 |
| `passes` | 1 至 128 个。`name` 标识实例，`kind` 标识已注册的操作。`reads`、`writes` 数组的顺序就是端口顺序，分别最多 32 和 8 个。`effect` 为 true 时即使没有输出也保留。 |
| `params` | 每个操作最多 4 个数，绝对值不超过 1000000。具体含义与更严格的取值范围由宿主检查。 |

通用解析器最多接受 131072 字节，拒绝重复字段、未知字段和未注册的操作。`Apply` 的宽高范围为 1 至 16384，最后一项是图内纹理字节预算。相同源码、尺寸和足够的预算可复用旧计划，`revision` 不增加。`Resize` 重新应用当前源码。配置无效或预算不够时读取 `p.error`，原计划与尺寸仍可用。不要在 `Render` 期间应用配置。

调用 `p.Render(renderer)` 时，`renderer` 实现 `rendergraph.Renderer`。在 `Pass(plan,index)` 里读 `Operation`、`ParameterCount`、`Parameter` 和各端口槽号，再提交宿主命令。执行失败查看 `p.plan.executionError`。若宿主有额外的端口或格式要求，先在独立候选中编译和检查，再替换活动实例。

## 实际工程

[Tidal Garden](../../examples/TidalGarden/README.md) 只接受 `Reef → SpatialTemporal → Display` 的有效连接和全尺寸 RGBA16F 目标，额外限制输入配置为 64 KiB。该示例提供可复制的配置、实际渲染器和固定帧对照。这里的半分辨率测试配置不适用于这个宿主。

## 复验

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
