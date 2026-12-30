# BlackEngine ShaderGraph

用 JSON 声明材质节点图，校验成有向无环图，再离线生成 **WGSL、GLSL 1.20 或 MSL** 片元源码。纯 Wang，不加载插件、不执行图里的代码，不依赖 GPU 或宿主 API。定位类似 Unity Shader Graph / UE Material Graph 的可复用子集；节点集合、JSON 格式与生成代码均为 BlackEngine 自有，不兼容它们的资源格式或 HLSL。

## 接入

```toml
[dependencies]
shader_graph = { path = "packages/BlackEngine-ShaderGraph" }
```

```wang
import shader_graph;
@Version("1")

fn main() {
    const g = shader_graph.Compile(shader_graph.Rim());
    Assert(g.ok);
    const wgsl = g.Wgsl();
    const glsl = g.Glsl();
    const msl = g.Msl();
    Assert(wgsl.ok && glsl.ok && msl.ok);
}
```

`Compile(text)` 返回 `Graph`：`ok`、`error`、`name`、`hash`、`Describe()`、`OrderText()`、`Count()`、`Emit(target)` / `Wgsl()` / `Glsl()` / `Msl()`。`Code` 包含 `ok`、`error`、`target`、`source`、`hash`。源码摘要文件见 [Rim.shadergraph.json](examples/Rim.shadergraph.json)，等价的 `shader_graph.Rim()` 可直接用于测试。

CLI 只读一个不超过 4 MiB 的图文件并向标准输出打印源码：

```powershell
wang run cli/Main.wang -- examples/Rim.shadergraph.json wgsl
wang run cli/Main.wang -- examples/Rim.shadergraph.json glsl
wang run cli/Main.wang -- examples/Rim.shadergraph.json msl
```

## 图格式

```json
{
  "format": "be.shadergraph/1",
  "name": "Rim",
  "nodes": [
    {"id": 1, "kind": "UV"},
    {"id": 2, "kind": "Scalar", "value": 250},
    {"id": 3, "kind": "Multiply", "a": 1, "b": 2},
    {"id": 4, "kind": "Texture", "uv": 3},
    {"id": 5, "kind": "Output", "color": 4}
  ]
}
```

- 根对象仅含 `format`、`name`、`nodes`。`name` 为 1 到 64 个可见字符，`nodes` 为 2 到 4096 个节点；图文件上限 4 MiB，JSON 词元上限 524288。
- 节点 `id` 为 1 到 65535 的唯一整数；`kind` 区分节点。引用字段使用节点 `id`。输出节点只能有一个，不能被其他节点引用。
- 所有值统一是 `vec4`，逐通道计算；节点按依赖拓扑排序生成，未从 `Output` 可达的节点不会出现在源码中。声明顺序不影响 `Graph.hash` 或生成源码。
- 所有数只接受非负十进制整数，拒绝重复键、未知字段、越界、缺失引用、自引用、环、多输出和额外文本。`Scalar.value` 为千分比（0 到 4000），`Constant.color` 为 `0xRRGGBB`。图的 `hash` 与三个目标的 `Code.hash` 均稳定且非零。

| 节点 | 额外字段 | 生成语义 |
| --- | --- | --- |
| `UV` | — | `(uv.x, uv.y, 0, 1)` |
| `Time` | — | 四通道均为材质时间 |
| `VertexColor` | — | 顶点色 `vec4` |
| `Constant` | `color` | RGB24 转线性 0..1，alpha 为 1 |
| `Scalar` | `value` | `value / 1000` 广播到四通道 |
| `Texture` | `uv` | 采样绑定纹理，返回 RGBA |
| `Sin`、`Saturate`、`OneMinus` | `a` | `sin`、`clamp(0,1)`、`1-a` |
| `Add`、`Subtract`、`Multiply`、`Divide`、`Pow` | `a`、`b` | 逐通道；`Divide` 使用 `b + 0.000001` 避免零除 |
| `Lerp` / `Smoothstep` | `a`、`b`、`t` | `mix(a, b, t)` / `smoothstep(a, b, t)` |
| `Dot` | `a`、`b` | 四通道广播点积 |
| `Step` | `a`、`b` | `edge=a, x=b`，`step(a,b)` |
| `Fresnel` | `a`、`b` | `pow(1 - saturate(a), b)` |
| `Abs` / `Frac` / `Normalize` | `a` | `abs` / `fract` / `normalize(a + 0.000001)` |
| `Output` | `color`，可选 `emissive` | 输出 `vec4(base.rgb + emission.rgb, clamp(base.a, 0, 1))` |

`Output` 省略 `emissive` 时发光项为零向量。`Emit("hlsl")` 或未知目标被拒绝并返回空源码。

## 发射契约

生成源码是自包含的片元阶段，宿主负责提供输入、uniform、纹理与管线。

| 目标 | 入口 | 绑定 | 片元输入 | 时间 |
| --- | --- | --- | --- | --- |
| WGSL | `@fragment fn fragment(input: FragmentInput) -> @location(0) vec4<f32>` | group 0：binding 0 `MaterialParams`，binding 1 `texture_2d<f32>`，binding 2 sampler | `@location(0) uv: vec2<f32>`，`@location(1) color: vec4<f32>` | `material.time` |
| GLSL 1.20 | `void main()` 写 `gl_FragColor` | `uniform vec4 materialParams`、`uniform sampler2D materialTexture` | `varying vec2 graphUv`、`varying vec4 graphColor` | `materialParams.x` |
| MSL | `fragment float4 fragment_main(...)` | buffer 0 `MaterialParams`、texture 0、sampler 0 | `FragmentInput` 的 `uv`、`color` | `params.time` |

- 只生成片元阶段；顶点阶段、管线状态、绑定组与绘制由宿主提供。GLSL 1.20 与 MSL 的输入名字是公开契约，修改前需同步宿主。
- GLSL 1.20 不支持原生 `saturate`，三目标都统一发射 `clamp`，以保持相同语义。
- `Time` 与 `UV` 是动画输入；图本身不读取墙钟、随机源或全局可变状态。

## 编辑

`Edit(raw, id, field, value)` 修改已有节点的整数字段或引用。校验修改后的候选；失败返回原文与错误，成功返回重新序列化的新文本。`id`、`kind` 不可编辑，未知节点或字段拒绝。

## 编辑布局与 CPU 实时预览

- `src/EditorDocument.wang`：编辑器文档 `be.shadergraph.editor/1`，含 `format`、`graph`（核心图）、`layout`（`be.shadergraph.layout/1` 节点坐标）。`LayoutParse` 校验 0..4096 个唯一 `id` 与 x/y -100000..100000，`Open` 校验核心图与坐标引用一致，`Serialize` 输出规范 JSON。
- `src/Preview.wang`：CPU 预览器，按同一拓扑序求值 `vec4` 千分比，内置 8×8 棋盘纹理、UV、时间、顶点色与全部节点，输出打包 RGB24 和 P6 PPM。`cli/Preview.wang` 可传入核心图或编辑器文档：

```powershell
wang run cli/Preview.wang -- examples/Pbr.shadergraph.json 64 64 500 build/shadergraph-preview.ppm
pwsh -NoProfile -File ./scripts/ppm2png.ps1 -In build/shadergraph-preview.ppm -Out build/shadergraph-preview.png
```

`scripts/ppm2png.ps1` 现用纯 .NET `DeflateStream` + CRC32/Adler32 写 PNG，跨平台可用。macOS M4 实测 64×64 PBR 预览 PNG 为 1620 B、CRC 全真、像素可见且非黑；PBR 图生成的 WGSL 在 Chrome 硬件 WebGPU `apple metal-3` 编译 0 error。

## PBR 顶点阶段与四目标 G-buffer

`src/PbrGraph.wang` 定义 `be.shadergraph.pbr/1`：`format`、`name`、`vertex`（`be.shadergraph/1` 位移图，Output.color.r 为千分比法线位移）和 `g_buffer` 五槽（`base_color`、`metallic`、`roughness`、`normal`、`emissive`，每槽为 0..4000/0..1000 整数千分比或 `be.shadergraph/1` 子图）。`Emit/Wgsl/Glsl/Msl` 输出：

- WGSL：`@vertex vertex_main` + `@fragment fragment_main -> GBufferOut`，`@location(0..3)` 四目标；顶点纹理采样用 `textureSampleLevel`。
- GLSL 330：`#version 330`，`layout(location = 0..3) out`，顶点用 `textureLod`，片元用 `texture`。
- MSL：`vertex_main` + `fragment_main -> GBufferOut`，`[[color(0..3)]]`，顶点用 `sampleLevel`。

生成与硬件验证：

```powershell
wang run cli/Pbr.wang -- example wgsl > build/pbr-surface.wgsl
pwsh -NoProfile -File ./tools/test-shader-graph.ps1
```

macOS M4 Chrome 硬件 WebGPU `apple metal-3` 实测：`createShaderModule` 0 error，`createRenderPipelineAsync` 四目标 `rgba8unorm` 成功；实绘三角形后四张附件中心读回分别为 `[139,0,0,255]`、`[64,107,0,255]`、`[219,216,128,0]`、`[61,61,61,255]`，非零字节 `2704/4056/4056/5408`。

## 交互式编辑器与实时 GPU 预览

- `src/GuiEditor.wang`：`GuiState` 状态机（命中测试、拖拽、平移缩放、增删节点、字段编辑、32 步撤销、确定性画布绘制与 CPU 预览缩略图、`GuiPbrEmit`），严格所有权通过。
- `web/editor.html`、`web/editor.mjs`、`web/editor-server.mjs`：浏览器节点图 + WebGPU 实时预览；每次改动经当前 Wang 编译器 `cli/Main.wang` / `cli/Pbr.wang` 编译 WGSL。
- 运行：`node packages/BlackEngine-ShaderGraph/web/editor-server.mjs 4173`，浏览器打开 `http://127.0.0.1:4173/`；硬件验证 `node packages/BlackEngine-ShaderGraph/web/verify-gui-preview.mjs`。
- 实测（macOS M4 Chrome `apple metal-3`）：节点增删 + 拖拽 + PBR 切换，`edits=2, compiles=4`，片元像素 `[61,61,255,255]`、G-buffer 像素 `[219,0,0,255]`，错误与控制台日志为空；Windows PE32+ Wine `scripts/kiri/sg-gui-check.wang` 帧哈希与 macOS 一致。

## 边界

- `[implemented]` JSON DAG 校验、去重键检查、事务编辑、确定性拓扑排序、死节点裁剪、WGSL/GLSL 1.20/MSL 三目标发射、稳定摘要。
- `[implemented]` 真实编译校验（macOS Apple M4，2026-12-25）：`Rim` 与全节点图生成的 WGSL 经 Chrome 硬件 WebGPU `apple metal-3`（`isFallback=false`）`createShaderModule` 编译 0 error；生成的 GLSL 1.20 在 `wang-gui v0.3.3` 的 OpenGL 上下文编译并链接成功；生成的 MSL 经 `MTLDevice.makeLibrary(source:options:)` 编译，`fragment_main` 函数存在。
- `[implemented]` 编辑布局文档模型、CPU 预览器与 PBR 友好节点（Normalize/Dot/Step/Fresnel/Abs/Frac/Smoothstep，`examples/Pbr.shadergraph.json`）；仍不是可交互 GUI 窗口或完整多目标 PBR 输出（roughness/metallic/normal G-buffer）。
- `[implemented]` 顶点阶段位移图与四目标 PBR G-buffer（WGSL/GLSL 330/MSL），硬件 WebGPU 管线与像素读回通过；尚未接入完整 Player 延迟光照 Pass。
- `[implemented]` 纯 Wang 交互编辑状态机 + 浏览器节点编辑器与 WebGPU 实时片元/PBR G-buffer 预览（本地编译桥）；尚未接入工程纹理绑定与 3D 材质视口。
- `[planned]` 纹理通道打包与 HLSL/SPIR-V 发射。
- 当前所有值都是 `vec4` 且只发射片元阶段，适合风格化/2D/后处理/轻量材质；不是 Wang Shader `*.wshader` 前端，也不替代它。

## 无窗口复验

在 BlackEngine 仓根用 pwsh 7.7：

```powershell
. ./scripts/guard.ps1
$w = Get-Wang
Push-Location packages/BlackEngine-ShaderGraph
try {
    Invoke-BeProcess $w @('package-graph','src/ShaderGraph.wang') 45
    Invoke-BeProcess $w @('check','src/ShaderGraph.wang','--ownership') 45
    Invoke-BeProcess $w @('test','tests/ShaderGraph.test.wang','-j','1') 60
    Invoke-BeProcess $w @('test','tests/ShaderGraph.test.wang','-j','1','--native') 90
    Invoke-BeProcess $w @('run','cli/Main.wang','--','examples/Rim.shadergraph.json','wgsl') 60
} finally { Pop-Location }
```

十一个测试覆盖：三目标确定性输出、拓扑顺序与死节点裁剪、全部节点类型、重复键/坏引用/环/越界拒绝、事务编辑、301 节点链与 65535 节点 ID / 4097 节点拒绝、PBR 节点与 CPU 预览、编辑布局文档往返与拒绝、以及 PBR 顶点/G-buffer 图 3 项。VM 与 native 各 14/14。严格所有权检查为 3 个模块、95 个函数、17 个结构体，0 条诊断；`package-graph` 含内嵌 `jsonwire` 与 `utf8`，无诊断。真实 GPU 编译是一次独立的本机验收，不包含在无窗口脚本里；未在 Windows、Linux 或其他 GPU 上复跑。

## Wang 1.0.11 scoped renderer qualification

Actual official Wang 1.0.11 Apple ARM64, `CWANG=0`, empty PATH. Compiler SHA256
`da1e03b7ec26f5a51114ba8cb23aaad987791f16a361fcdc2c4cd2a0422f9f9b`.
Canonical semantic import-only migration; tests retain their original assertions.
Strict ownership checks zero diagnostics on all admitted graphs. `ShaderGraph, PbrGraph, ShaderGraphEditor`:
Source VM 11/11, WBC 11/11, native 11/11; no failures, skips or unsupported cases.
Headless shader graph, PBR lowering, document and CPU preview only. CLI Main/Pbr/Preview pass strict source check only; GuiEditor linked engine Image graph and actual GPU shader execution remain outside this gate. Earlier receipts above are historical, not current full renderer qualification.

WBC raw receipt SHA256:
- `ShaderGraph-PbrGraph.wbc.json`: `0a3c2f6bb255f7e1514ed05e20f9329c6140d47a310e25594f17cdde4346d757`
- `ShaderGraph-ShaderGraph.wbc.json`: `f2cd8aeff099ff98099571938ca92c9801d979840025949066f8523848addfce`
- `ShaderGraph-ShaderGraphEditor.wbc.json`: `cb058e4b5761018d5463a54a373b5ab1913b050d7327b156aaa88007aea1d53c`
