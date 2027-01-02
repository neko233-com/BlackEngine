---
name: blackengine-rendering
description: BlackEngine 渲染与图形：软件光栅参考、D3D12/WGL/Vulkan/Metal/WebGPU 后端边界、3D 场景与材质、PBR 数学库、NPR/PBR 模板、SRP 构建流水线、RenderGraph、PostFX、后处理卷、Wang Shader（*.wshader/wsc）、ShaderGraph、2D Shader、粒子/VFX、VirtualGeometry 与性能档位。用于材质、Shader、后处理、渲染管线与画面验收。
license: MIT
metadata:
  author: neko233-com
  version: "0.1.0"
---

# BlackEngine 渲染与技术美术

**Related skills:** `blackengine-optimization`、`blackengine-platform-export`、`vbuilder`、`blackengine-gameplay-frame`。

先确认目标平台、图形后端与能力状态，再做画面。不要用 Unity/Godot 的 Shader 或管线概念套 BlackEngine。

## 1. 能力地图（以最新 `docs/unity-parity.md` 与各模块文档为准）

| 层 | 入口 / 文档 | 边界 |
| --- | --- | --- |
| 软件光栅 | `src/render/*`、`docs/bench.md` | 参考实现与离屏回读；透视图元、深度、方向光、阴影 |
| 原生 GPU 宿主 | Windows 默认 D3D12，可显式选 WGL。Android 与 Linux 使用 Vulkan，macOS 与 iOS 使用 Metal，浏览器单线程优先 WebGPU | 各端实测范围见 `docs/windows-graphics.md`、`docs/webgpu-web-validation.md`、`docs/android-player.md` |
| 3D 场景 / 材质 | `assets/*.scene`、`docs/scene-format.md`、`docs/scene-gpu.md` | 静态场景可烘焙 upack；动态角色/蒙皮能力分模块 |
| PBR | `BlackEngine-PBR`、`blackengine-pbr`、`BlackEngine-template-PBR` | 着色数学库；不等于完整 PBR 渲染管线 |
| NPR / 卡通 | `BlackEngine-template-NPR`、`blackengine-template-npr` | 风格化渲染模板 |
| SRP 构建流水线 | `src/tools/Srp.wang`、`docs/srp-build-pipeline.md` | 渲染管线资源构建，与引擎运行时分开验证 |
| RenderGraph / PostFX | `packages/BlackEngine-RenderGraph`、`packages/BlackEngine-PostFX`、`packages/BlackEngine-SRP` | 可选包，经 `be package plan <project> ...` 接入 |
| 后处理卷 | `docs/post-processing.md`、`docs/post-volume.md` | CPU 软件链路与 GPU volume 通道分开记；亮度/对比度/饱和度/暗角/泛光/色调映射 |
| Wang Shader | `*.wshader`、`wsc`（独立 `wang-shader-compiler`）、`docs/shader.md` | 自有语言，**不是 HLSL 方言**；发射 SPIR-V / WGSL / MSL |
| ShaderGraph | `packages/BlackEngine-ShaderGraph`、`docs/shader-graph` 测试 | `be.shadergraph/1` JSON DAG；校验后发射 WGSL/GLSL 1.20/MSL 片元 |
| 2D Shader | `docs/shader2d.md`、`tools/shader2d.ps1` | 图集绘制、描边、受击闪色、溶解、乘色、透明度 |
| 2.5D / 公告板 | `docs/billboards.md`、`docs/world-canvas.md` | 3D 空间中的 2D 面片与 UI |
| 粒子 / VFX | `docs/particles.md`、`docs/vfx.md`、`docs/vfx-studio.md`、`packages/vfx`、`packages/vfx-render` | CPU 粒子池与 VFX1 实例化分两套路径 |
| VirtualGeometry | `docs/virtual-geometry.md` | `[partial]`：层级/剔除/烘焙/WebGPU overlay 已做，不等于完整 Nanite |
| 性能档位 | `docs/performance-tiers.md` | 低/中/高/极致四档；`DeviceCaps` + `CapabilityTier` |

## 2. 工作流

1. **定目标与预算**：目标平台、分辨率、帧预算、是否允许 GPU 需求；查 `docs/platforms.md` 与对应端文档确认能力。未验证的能力不要写进验收承诺。
2. **先数据后代码**：场景/材质/灯光先通过场景与资源图编辑（`blackengine-editor-agent`、`tools/read-graph.ps1`），再改 Shader/管线。
3. **Shader**：新 Shader 优先用 `.wshader` 或 ShaderGraph；不要引入 HLSL/DXC 依赖。UI 与 2D 特效走 `shader2d`。
4. **后处理**：明确是 CPU 软件后处理还是 GPU post volume；参数越界要拒绝，scratch 缓冲复用。
5. **验证**：离屏/帧回读与像素对比，记录后端、硬件、分辨率与哈希；不同后端的数字不能互相替代。

### 可选 CPU 粒子步进预检

- 普通 `SimStep` / `ParticleEffect.Step(dt)` 语义不变。需在交互或提交绘制前确保本步存活粒子的运动结果仍处于已有数值域时，显式调用 `SimStepChecked(pool,cfg,dt,maxScans)`（`src/particles/Sim.wang`）或 `ParticleEffect.StepChecked(dt,maxScans)`。
- 仅使用构造器拥有的原始、彼此独立的 SoA 列表（包括 state/free），同步独占 pool 与 config；不替换字段、不制造结构别名、不在调用期间并发修改。此接口不提供任意原始列表身份/别名验证，不保证分配失败、异常或任意未约束输入的回滚。
- `maxScans` 为 0..262144 个逻辑槽扫描预算（不是帧时、堆或吞吐保证）；有效非空 pool 需要两次 capacity 扫描，空 pool 一次。预检触及字段的列表长度、存活数、空闲前缀及本步运动结果，临时位集至多 16 KiB。在上述所有权契约下，检测到的逻辑拒绝发生在写槽之前，返回 `Ok=false` 且计数归零；成功返回本步后存活数、退役数和逻辑扫描数，不替换 pool，不重置发射器。
- [定向验收](https://github.com/neko233-com/BlackEngine/actions/runs/53239034447) 使用官方 Wang 1.1.0、Linux x64、`CWANG=0`；`tests/ParticlesCheckedStep.test.wang` 三个新案例均通过 Source 3/3、Native 3/3，Sim / ParticleEffect / 测试文件严格所有权检查 3/3。直接相对源码闭包，最大四槽样本；未执行 WBC、旧全量测试、渲染器/设备或其他平台验证，不作为整个引擎或性能验收。

### 可选 CPU 粒子存活方形包围盒

- `SimLiveSquareBounds2D(pool,originX,originY,maxScans)`（`src/particles/Sim.wang`）只读计算存活槽的轴对齐、不旋转纯色方形并集；传入两个零坐标得到 pool 局部空间，或传入与 stock 预裁剪方形表达式一致的显式平移。使用当前尺寸曲线，并包含透明粒子和零尺寸点；不根据 alpha 排除存活槽。
- 仅在构造器拥有的原始、彼此独立 SoA 字段保持原身份、调用者整个扫描期间同步独占读取 pool 的契约下使用。不允许结构替换/别名或并发修改；本接口不验证 backing-list 身份。返回脱离 pool 的标量样本，状态变化后须重算，不是帧或缓存令牌。
- `maxScans` 为 0..131072 个逻辑槽扫描预算，容量不得超过它；成功返回 `Ok`、`HasBounds`、`Count`、`ScannedSlots` 和 Min/Max 坐标。空 pool 是成功且无包围盒；预算、存活数、触及字段长度或数值域等检查拒绝时返回 `Ok=false` 且全部计数/坐标归零。不是帧时、吞吐或整个 pool 一致性保证。
- 此几何仅涵盖 stock 未裁剪方形，不能直接用于证明像素/光栅边界或安全剔除。旋转、缩放、自定义精灵、世界/相机变换、Shader 扩张、裁剪及后续计算均不覆盖；没有接入渲染器或修改默认模拟/提交绘制路径。
- [定向验收](https://github.com/neko233-com/BlackEngine/actions/runs/53241632425) 使用官方 Wang 1.1.0、Linux x64、`CWANG=0`；`tests/ParticlesLiveBounds.test.wang` 两个新案例（稀疏槽/平移与空池/拒绝）通过 Source 2/2、Native 2/2，Sim / 测试文件严格所有权检查 2/2。只验证这一直接相对源码闭包，未执行 WBC、旧测试、实际绘制/剪裁/剔除、设备或其他平台验证。

### 可选已发布粒子记录分页

- `PixelInstanceBuilder.SnapshotRecordPage(expectedGeneration,offset,maxRecords)`（`src/particles/PixelInstances.wang`）仅适用于普通 builder；预期代际必须匹配同一个 builder 当前已发布的正数代际。调用者须在整个同步读取期间独占该 builder；代际不是跨实例身份或延迟操作授权。
- Begin 后尚未 Finish 时仍只读取上一代已发布的 Active，不读 Stage；Abort 保持上一代。新代际发布后旧代际请求拒绝，已返回的页保持独立。scratch-only builder 可重复使用代际，因此明确拒绝分页；原有 scratch 和 Snapshot 路径不变。
- `offset` 为 0..TotalRecords 的记录序号，`maxRecords` 为 1..1024；成功返回 Generation、TotalRecords、Offset、Count、NextOffset 和 Records。末尾/空发布是成功零记录，非法请求返回 Ok=false、零计数及空字节。保留原 BPI1 画家顺序，每项 32 字节、页至多 32 KiB；只复制选定已发布记录，不扫描或复制完整包。
- Records 是独立、可修改的原始记录字节，不含 BPI1 头，不是完整实例包或可直接提交的 GPU 数据。可供显式检查裁剪后矩形、slot/sourceId 与 additive 等；不自动接入 Canvas/渲染器，不证明光栅、遮挡、GPU、设备或吞吐/总内存指标。
- [定向验收](https://github.com/neko233-com/BlackEngine/actions/runs/53244403868) 使用官方 Wang 1.1.0、Linux x64、`CWANG=0`；`tests/ParticlePixelRecordPage.test.wang` 两个新案例（裁剪/顺序/代际与空发布/scratch 拒绝）通过 Source 2/2、Native 2/2，PixelInstances / 测试文件严格所有权检查 2/2。仅此直接相对源码闭包；未执行 WBC、旧测试、实际渲染、GPU/设备或其他平台。

### 可选实体控件阻挡粒子交互

- `CanvasImpulseParticleAtUnlessSolidControlBlocks`（`src/ui/CanvasSystem.wang`）为纯色、无纹理/字形的已发布 PixelQuads 提供显式点击点阻挡策略；原 `CanvasImpulseParticleAt` 仍是直接指定效果的接口，保持原有行为。
- 使用相同 clean 已发布帧、相同 builder/Canvas 与目标像素；调用者须同步独占原构造器拥有的 Canvas、batch、布局与原始独立 pool SoA 字段，不允许未追踪的结构/布局修改或并发 pool 变化。不主动 Layout、不改视觉状态；模态、滚动面板、focus/press/capture 等原有拒绝条件保留。
- 沿已发布稳定画家顺序，只有目标效果之后、可见且裁剪后非空的纯色不透明 panel/button 半开矩形包含点击点时阻挡；前面的控件、group、隐藏/空节点及后续粒子不独立阻挡。拒绝返回 Ok=false、零计数，不改速度/采样代际；通过时复用原显式冲量的目标、裁剪与运动预算检查。只检查点，不覆盖整个半径、纹理/字形/粒子 alpha、真实像素/光栅遮挡、GPU 或物理输入路由。
- [定向验收](https://github.com/neko233-com/BlackEngine/actions/runs/53245886388) 使用官方 Wang 1.1.0、Linux x64、`CWANG=0`；`tests/CanvasSolidParticleImpulse.test.wang` 两个新案例通过 Source 2/2、Native 2/2，CanvasSystem / fixture 严格所有权检查 2/2。覆盖前景阻挡、原接口对照、后方/隐藏/裁剪边界、dirty 帧与纹理 profile 拒绝；仅合成 CPU 包数据/模拟，不代表实际渲染、GPU/设备、性能、WBC、旧全量测试或其他平台验收。

## 3. 常用验证入口

```powershell
pwsh -NoProfile -File tools/test-shader2d.ps1
pwsh -NoProfile -File tools/test-shader-graph.ps1
pwsh -NoProfile -File tools/test-post-settings.ps1
pwsh -NoProfile -File tools/test-vfx-graph.ps1
pwsh -NoProfile -File tools/test-vfx-render.ps1
pwsh -NoProfile -File tools/test-vfx-studio.ps1
pwsh -NoProfile -File tools/test-pixel-studio.ps1
pwsh -NoProfile -File tools/test-canvas-gpu.ps1
```

- 像素验收见 `docs/visual-verification.md`、`docs/webgpu-web-validation.md`、`tools/windows/*` 对应脚本。
- 性能相关见 `docs/frame-budget.md` 与 `blackengine-optimization`。

## 4. 红线与边界

- 不要声称某后端在所有平台可用：iOS Metal 目前多为源码导出/未实机；WebGPU 仅在浏览器宿主；Vulkan 为 `[partial]`。
- 不把软件光栅结果当作 GPU 实机画面证据。
- 不在每帧重建图集/管线/大对象；合批与缓存优先。
- 修改可共享管线/材质格式时同步 `docs/interface-lock.md` 与对应回归脚本。
