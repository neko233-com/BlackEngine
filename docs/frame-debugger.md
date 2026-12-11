# Frame Debugger — tools/frame_debugger.wang

Unity Frame Debugger 的引擎侧等价物：**显式记录一帧的 draw 事件 → 纯函数游标逐步定位 → 软件回放单 draw → 确定性文本/PNG 证据**。纯 Wang，无墙钟、无随机、无顶层可变全局。不启动游戏即可用捕获快照验收，适合非程序人员按命令逐 draw 看图。

## 边界（先读）

| 能力 | 状态 |
|---|---|
| 引擎侧显式记录 draw（pass / draw id / 顶点数 / 索引数 / pipeline / shader / target image / viewport / scissor / blend / depth / cull） | [implemented] `FrameCapture` |
| 纯游标导航 StepNext / StepPrev / GotoDraw / FilterByPass / ToggleIsolate / ToggleDraw（返回新状态，不改入参） | [implemented] `FrameDebugger` |
| 单 draw 软件回放（复用 `render/raster.wang` 的 `draw_triangle`）+ nonblack / frame_hash 对比 | [implemented] `Isolate` / `ProveIsolate` |
| 确定性报告（逐 draw 一行 + SUMMARY draws/verts/idx/tris/passes/bytes），双跑字节一致 | [implemented] `BuildReport` |
| 落盘 PNG `build/shots/frame-debugger-isolate.png`，签名 + 非黑 + hash 复核 | [implemented]，见命令 |
| 真 GPU draw call 拦截（Vulkan queue 录制 / 渲染通道回调注入） | [planned] / [blocked]：当前引擎只向软件 framebuffer 提交；`graphics/vulkan.wang` 无 queue-submit 回调注册点，Wang 侧无法枚举已录制命令。本车道**只做引擎侧显式记录 + 软件回放**，不伪造 GPU trace。 |
| scissor 在回放中的逐像素裁剪 | [partial]：recorded 且回放后按矩形遮黑；viewport 用 target image 尺寸表达，不做透视投影重算。 |

## 数据模型

- `FrameCapture` — `frame/width/height` + `events: List<DrawEvent>` + `added/rejected`。`CaptureNew` / `CaptureAdd` / `CaptureCount` / `CaptureValidate` / `CaptureDrawAt` / `CaptureFind`。所有状态显式传参，无单例。
- `DrawEvent` / `DrawDesc` — 每个 draw 的元数据 + `geometry: List<raster.Vertex>` / `index_data: List<int64>`（回放载荷）。`DrawDescNew` 填安全默认值，调用方可改 `pipeline_id/shader_id/viewport/scissor/blend/depth/cull`。非法输入（负 id/计数、payload 长度不符、scissor 越出 viewport、重复 id）返回明确错误，不静默丢弃。
- `FrameDebugger` — 纯游标：`index`（-1 = 未选）、`pass_filter`、`isolated`、`hidden: List<int64>`。`DebuggerNew` / `StepNext` / `StepPrev` / `GotoDraw` / `FilterByPass` / `ToggleIsolate` / `ToggleDraw(cap, d, draw_id)` / `DebuggerDraw` / `DebuggerDescribe` / `VisibleCount`。每个函数复制状态后返回新游标，入参不变。越界 `GotoDraw` 返回 `ok=false` + 错误文本。
- `ReplayScratch` — 调用方持有的 `image.Image` + `raster.RasterStats`，跨 draw 复用；`ScratchNew` 只分配一次。帧内不新建大对象。
- `IsolateResult` / `IsolateProof` — `Isolate(cap, draw_id, scratch)` 只画一个 draw；`ReplayVisible(cap, cursor, scratch)` 画到游标为止的所有可见 draw；`ProveIsolate` 对比期望 nonblack / hash，不符时给出具体差异。
- `FrameReport` — `BuildReport(cap)` 返回统计 + 文本；`ReportText(cap)` 等价快捷方式。`bytes` 定义为报告文本总字节数（含换行），用不动点计算，双跑一致。

## 命令（单文件，不跑全量）

设编译器路径：

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
$be = "C:\Users\14170\Desktop\Code\neko233-Projects\BlackEngine"
Set-Location $be
```

自检与双端测试：

```powershell
& $w check src\tools\frame_debugger.wang
& $w check tests\frame_debugger.test.wang
& $w test tests\frame_debugger.test.wang -j 1 -v
& $w test tests\frame_debugger.test.wang -j 1 --native -v
```

**Editor 无运行预览**（不启动游戏，只回放 7 号快照；输出逐 draw 一行 + 每 draw 的 isolate hash）：

```powershell
& $w test tests\frame_debugger.test.wang preview -j 1 -v
```

只看报告 / 只看隔离 PNG：

```powershell
& $w test tests\frame_debugger.test.wang report -j 1 -v
& $w test tests\frame_debugger.test.wang png -j 1 -v
```

PNG 落在 `build/shots/frame-debugger-isolate.png`（64×48，draw id 2）。测试直接读回字节复核 PNG 签名、IHDR（64×48，8-bit RGB）与文件大小；`nonblack=900` / `hash=-7431175640292025` 来自隔离回放本身并由 `ProveIsolate` 对固定期望值断言。未调用 `visual_verify`：其 `Fs.Exists` / `List.Join` 在新编译器 AOT 下不可用（见下）。

## 实测结果

### 本机实测（2026-12-11，新编译器 wang 1.0.0）

检查：

```
wang check src\tools\frame_debugger.wang
ok: 15 module(s), 306 function(s), 33 struct(s)
wang check tests\frame_debugger.test.wang
ok: 17 module(s), 366 function(s), 35 struct(s)
```

解释器：

```
wang test tests\frame_debugger.test.wang -j 1 -v
result: 10 passed, 0 skipped, 0 failed, 10 total
isolate draw=2 nonblack=900 hash=-7431175640292025
png bytes=9332 nonblack=900 hash=-7431175640292025
```

native AOT：

```
wang test tests\frame_debugger.test.wang -j 1 --native -v
native: 10 passed, 0 failed, 0 unsupported, 1 file(s)
isolate draw=2 nonblack=900 hash=-7431175640292025
png bytes=9332 nonblack=900 hash=-7431175640292025
```

双端同一 `DemoCapture` 的 draw 2 隔离图：`nonblack=900`、`frame_hash=-7431175640292025`，PNG 9332 字节。报告 704 字节：

```
FRAME-DEBUGGER v1 frame=7 size=64x48 rejected=0
DRAW draw=1 pass=shadow verts=3 idx=3 pipe=shadow-depth shader=depth-only target=shadow-map vp=0,0,64,48 sc=0,0,64,48 blend=off depth=less-write cull=back
DRAW draw=2 pass=scene verts=3 idx=3 pipe=scene-opaque shader=lit-forward target=main vp=0,0,64,48 sc=0,0,64,48 blend=off depth=less-write cull=back
DRAW draw=3 pass=scene verts=3 idx=3 pipe=scene-opaque shader=lit-forward target=main vp=0,0,64,48 sc=0,0,64,48 blend=off depth=less-write cull=back
DRAW draw=4 pass=ui verts=3 idx=3 pipe=ui-batch shader=ui-unlit target=main vp=0,0,64,48 sc=6,6,40,28 blend=alpha depth=always cull=none
SUMMARY frame=7 draws=4 verts=12 idx=12 tris=4 passes=3 bytes=704
```

### 编译器能力边界（实测，非本车道可修）

- AOT 不支持 `Fs.Exists` → 测试不调用它，直接读回 PNG 字节证明存在。
- AOT 不支持 `List.Join` → 测试用逐字节 hex 拼接 + `fs.write_bytes` 写 9 KB PNG；不复用 `image_io.save_png`。
- AOT 不支持 `byte[]` → 测试不用 `fs.write_byte_buf`。
- 解释器全像素 PNG 解码（`fs.read_bytes` 逐字节 `Substr`）在 96×64 上约 2 分钟，故降到 64×48 且只做头部校验；完整逐像素解码未验证。`visual_verify` 的 `verify_headers` 同理未使用（它内部走 `Fs.Exists`）。

## 不变量与未验证

- 同一 `DemoCapture` 两次 `ReportText` 字节相同；两次 `Isolate` 的 `frame_hash` 相同（测试断言）。
- 导航函数不修改入参游标；`ToggleDraw` 重建 `hidden` 列表，不复用原引用。
- 所有 draw 顺序按记录序（稳定 id），不依赖哈希遍历。
- GPU 侧真实 trace、Vulkan queue 录制、scissor 的精确逐像素裁剪：见上表边界。
- `ReplayVisible` 的 cumulative 回放只用于快照 Inspection，未与 GPU 合成图逐像素比对（软件光栅与 GPU 管线数值不同，不做假等价比对）。
- 测试未断言 PNG 解码后的像素与回放像素逐点相等（AOT/解释器能力边界如上）；签名、头部、非黑、固定 hash 由回放侧断言。
- 帧内 scratch 复用由调用方保证：测试每次 isolate 新建 `ScratchNew`；引擎侧应在帧开始时建一次、帧内跨 draw 复用。
