# Wang Shader（`*.wshader`）与图形后端

> 源语言：Wang Shader，**独立语言**，不兼容 HLSL、不提供 HLSL 入口。
> 这里描述 Wang Shader 路线。[Windows D3D12 诊断](windows-graphics.md) 单独编译固定着色器，不依赖本工具。

## 0. 链路（唯一）

```
*.wshader ──wsc 前端（纯 Wang）──> 自有 IR ──> 发射器
   ├─→ SPIR-V  → Vulkan（Windows / Linux / Android）
   ├─→ WGSL    → Web / WebGPU
   └─→ MSL     → iOS / macOS
产物：*.spv / *.wgsl / *.msl / *.shader.json
```

**没有** HLSL 发射器、没有 DXC、没有 DXIL 输出。shader 侧外部编译器依赖 **0 个**。

## 1. 图形后端矩阵（就这 4 格）

| 平台 | 图形 | shader 产物 | 状态 |
|---|---|---|---|
| Windows | Vulkan | SPIR-V | P0(FFI) 后验证，**唯一 Windows 后端** |
| Linux | Vulkan | SPIR-V | 同后端，`[planned]` 未验证 |
| Android | Vulkan | SPIR-V | `[blocked]` 缺 NDK |
| iOS / macOS | Metal | MSL | MSL 全平台可生成；`metallib` 需 Xcode 或运行时编译 |
| Web | WebGPU | WGSL | 可离线生成；实跑 `[blocked]`（wasm 宿主 `has_gpu=false`） |
| 任意 | soft 光栅 | — | **已验证**，仅作参考实现与降级**校验**，不作发布后端 |

## 2. 运行期系统依赖（Vulkan）

| 平台 | 依赖 | 缺失时行为 |
|---|---|---|
| Windows | `vulkan-1.dll`（显卡驱动提供，系统级） | **必须报错**：`graphics: Vulkan loader not found (vulkan-1.dll). Install current GPU drivers.` 不许静默退回 soft |
| Android | `libvulkan.so`（系统自带） | 版本 < 1.1 明确报错 |
| Linux | `libvulkan.so.1` | 同上 |

加载方式：`LoadLibrary("vulkan-1.dll")` + `vkGetInstanceProcAddr`——正好吃 P0 的 FFI，这条也是 FFI 的第二组验收用例（第一组由 d3d12 改为 `vulkan-1`）。

## 3. 设计原则（逐条可验收）

| # | 原则 | 验收 |
|---|---|---|
| 1 | 一文件一模块，块嵌套 `material`/`variant`/`pass`/`use` | 改一个 pass 的 diff 不跨块 |
| 2 | **无宏**，变体用 `variant` 强类型声明 | 写 `#define` / `#pragma multi_compile` 编译期报错 |
| 3 | **无隐式全局状态**，IO 全是显式结构体 + `@semantic(...)` | 裸 `SV_Target` 报错 |
| 4 | 类型显式、**无隐式转换** | `float3 + float4` 报错 |
| 5 | 属性 + `@ui(...)` 即 Inspector，不需 CustomEditor | 加 `@ui(range)` 滑条自动出现 |
| 6 | `@binding(group, slot)` 显式；cbuffer 按 std140/std430 编译期校验 | 错位编译期报并指字段 |
| 7 | 内建库 `be.shaders.*` **源码**分发 | 内建 shader 源码可见 |
| 8 | 内建 shader 带离线预览图 | `planned`（需引擎软光栅） |
| 9 | `wsc format` 幂等、AST 可 dump、错误 `file:line:col` + 一行建议、双跑字节一致 | format 两次 sha256 相同 |

## 4. 语法形状（W1 冻结）

```
shader Lit {
    material {
        baseColor   : color             = @ui(color, label = "Base Color")
        roughness   : float             = 0.5 @ui(range(0.0 .. 1.0))
        mainTexture : texture2d<float4>  = @ui(texture, label = "Albedo")
    }

    variant Lighting { Forward, Deferred }

    use be.shaders.lighting.pbr
    use be.shaders.shadow.receive

    pass Forward {
        cull  back
        zwrite on

        vertex(input: VertexInput) -> VertexOutput { ... }
        fragment(input: VertexOutput) -> float4 { ... }
    }
}
```

## 5. MSL → `metallib`

| 路线 | 做法 | 代价 | 评价 |
|---|---|---|---|
| ① 构建期 | macOS 上编 `metallib` | 构建机要有一台 macOS | 可选，包内字节码、启动零编译 |
| ② 运行时 | `newLibraryWithSource` 现场编 MSL | 首次启动付编译开销（ms 量级，**需实测，不编数字**） | shader 侧零工具链 |

默认 **② + 构建期可选 ①**。

## 6. 阶段

| 阶段 | 内容 | 状态 |
|---|---|---|
| W0 | 通过 OpenSpec 冻结 wang-shader 语法规格 | [planned]，与 W1 同批 |
| W1 | 词法/语法/AST/语义/注解/std140/`format`；6 个内建 shader 源码 parse+check | 在跑 |
| W2 | IR + 常量折叠 + DCE；`*.shader.json` 反射 | `planned` |
| W3 | **SPIR-V 发射器（唯一后端）**，`spirv-val` 校验 | `planned` |
| W4 | WGSL / MSL 发射器 | `planned` |
| W5 | 真 GPU 联调（Vulkan 出图 vs soft 偏差比对） | `[blocked]` 需 P0 |

## 7. 外部依赖（终局）

| 依赖 | 用途 | 状态 |
|---|---|---|
| 第三方 shader 编译器 | — | **0 个**（DXC / SPIRV-Cross / Tint 全部移除） |
| NDK | Android 打包 | 必需（Google 工具链，与 shader 无关） |
| Xcode `metal` | 仅 iOS 路线 ① | 可选 |
| MSVC 链接器 | Windows 原生编译 | `[blocked]`（免链接器方案未跑通） |

运行期**零托管运行时依赖**：产物内嵌 SPIR-V / WGSL 文本 / MSL 源，图形依赖只有系统 Vulkan / Metal / WebGPU。

## 8. 可选 ShaderGraph 节点图（独立于 `.wshader` 前端）

[BlackEngine-ShaderGraph](../packages/BlackEngine-ShaderGraph/README.md) 是纯 Wang 可选包：读取 `be.shadergraph/1` JSON DAG，拒绝重复键、未知字段、坏引用和环，按稳定拓扑序生成 **WGSL、GLSL 1.20 或 MSL** 片元源码。所有值统一为 `vec4`，支持常量、标量、UV、时间、顶点色、纹理采样与常用数学节点，未引用节点不发射。图规模上限为 4096 节点、节点 ID/引用 1..65535、4 MiB JSON、524288 词元；更大的内容需拆分多个图。它不依赖 GPU 或编辑器，也不修改下面的 Wang Shader 阶段表。

2026-12-25 macOS Apple M4 实测：`Rim` 与全节点图输出在 Chrome 硬件 WebGPU（`apple metal-3`，非回退）均 0 编译错误；GLSL 1.20 在锁定 `wang-gui v0.3.3` 的 OpenGL 上下文编译链接成功；MSL 通过 `MTLDevice.makeLibrary(source:options:)` 编译且存在 `fragment_main`。这只是片元源码编译/链接，不是完整管线绘制，也不是 Wang Shader 的 SPIR-V/W2–W5 完成。当前缺节点编辑器、实时材质预览和 PBR 专用节点。

## 9. 当前真实状态

口径定案 `done`；W1 前端在跑；W3 SPIR-V 未开工；真 GPU 出图 `[blocked]` 需 P0；预览图 `planned`。另有独立可选 ShaderGraph 节点图包可离线发射并通过真实 WGSL/GLSL/MSL 编译，见 §8。

GLSL 1.20 运行时（`packages/shader2d`）的离线契约检查、驱动编译/链接日志探针与 CLI 见 [shader2d 调试与诊断](shader2d.md#调试与诊断)。
**别把"架构写好了"当成"能用了"。**
