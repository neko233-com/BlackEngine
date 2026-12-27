# 引擎图形设备规划与实际出货后端

Editor 使用宿主平台的图形 API，Player 使用游戏发布目标的图形 API。两者分别验证。以下列出 BlackEngine 计划接入的后端和目前可运行的范围。

| 平台 | 目标 | 当前接入 |
|---|---|---|
| Windows x64 | D3D12 | Player 默认 D3D12，Wang Embed 的 WBC 入口已通过无窗口检查。EXE/MSI 和 Editor 的 D3D12 呈现待 Windows 原机验收。当前 Editor 使用 WGL |
| macOS arm64 | Metal | 原生 Metal 窗口、网格深度和 BE2 几何读回已在 Apple M4 验证。Editor 当前使用 CGL，Metal Player 导出依赖带 Metal API 的 wang-gui 标签 |
| Linux x64 | Vulkan | X11／XWayland 原生 Player 支持无贴图 3D 构建入口。Linux 本机 GPU 和呈现待验。Editor 使用 GLX |
| iOS / iPadOS arm64 | Metal | Metal 工程导出。源码、模拟器编译、实际运行和真机签名分别验证 |
| Android | Vulkan | 主仓 Player 使用原生 OpenGL ES 3。独立 Vulkan 原型曾在 BlueStacks Air 呈现 Demo2D 120 帧，Wang 渲染层接入待完成 |
| 浏览器 | WebGPU | 优先 WebGPU，按 Web 平台策略支持 WebGL2 |

Windows Vulkan 和 D3D12 另有独立诊断入口。软件光栅用于离线校验和参考比对。

## GPU 调试

Metal 宿主可以用 `start_trace(host, absolutePath)` 和 `stop_trace(host)` 捕获指定命令队列。macOS 14+ 用 `MTL_CAPTURE_ENABLED=1` 启动开发程序，提交目标帧后停止捕获，在 Xcode 打开生成的 `.gputrace`。Apple M4 已验证原生绘制可生成该格式。参见 [Apple Metal 程序化捕获](https://developer.apple.com/documentation/xcode/capturing-a-metal-workload-programmatically)。

D3D12 的标准工具是 PIX GPU Capture 和 D3D12 Debug Layer。D3D12 Editor 的 PIX 捕获仍待 Windows 本机验证。参见 [Microsoft PIX GPU captures](https://learn.microsoft.com/en-us/windows/win32/direct3dtools/pix/articles/gpu-captures/pix-gpu-captures) 和 [GPU-based validation](https://learn.microsoft.com/en-us/windows/desktop/direct3d12/using-d3d12-debug-layer-gpu-based-validation)。

Vulkan 调试使用 `VK_LAYER_KHRONOS_validation` 和 `VK_EXT_debug_utils`。开发构建可用这些接口记录验证消息、给资源和命令段命名，再用 RenderDoc 读取标记。参见 [Khronos Vulkan 调试工具](https://docs.vulkan.org/guide/latest/extensions/VK_EXT_debug_utils.html)。

## Android Vulkan 原生宿主

目标是由 Wang AOT 持有 Vulkan 设备、交换链、资源与帧循环。Android 系统边界交付窗口、生命周期和输入事件。可用稳定导出符号接入 NativeActivity，或在需要 Android UI 和服务时复用薄 Activity 适配。两者都能让逐帧数据留在原生 Player。窗口销毁时，渲染线程须先停止使用该窗口。参见 [Android NativeActivity 生命周期](https://developer.android.com/ndk/reference/struct/a-native-activity-callbacks)。

Wang Release 1.0.0 已能生成 AArch64 Android 目标文件。NDK API 26 原型经导出符号隔离和链接裁剪生成了带 NativeActivity 入口的 ELF 共享库，四个加载段均为 16 KiB 对齐。产品化还需要 Wang 的共享库构建模式、稳定 C ABI 符号和库初始化入口，以及 Android 上的生命周期和 Vulkan 呈现验收。

Linux 和 Android 共享 Vulkan 命令录制、资源上传和同步规则，各自负责创建平台表面。先证明两个提交槽，按槽回收 CPU 上传区和命令缓冲，按交换链图像回收 present semaphore。避免现有原型中的逐帧姿势数组拷贝和单 fence 串行等待。用同设备同场景比较 CPU/GPU 帧耗时、p95/p99、丢帧和输入延迟；Android 帧节奏可接 AGDK Frame Pacing。参见 [Khronos 帧并行](https://docs.vulkan.org/tutorial/latest/03_Drawing_a_triangle/03_Drawing/03_Frames_in_flight.html)、[swapchain 信号量复用](https://docs.vulkan.org/guide/latest/swapchain_semaphore_reuse.html) 和 [Android Frame Pacing](https://developer.android.com/games/sdk/frame-pacing)。

## 桌面与移动端的共同架构

| 平台 | 系统入口 | Wang 原生渲染器 |
|---|---|---|
| Windows x64 | Win32 窗口消息和 DXGI 呈现 | Direct3D 12 |
| macOS arm64 | AppKit 和 CAMetalLayer | Metal |
| iOS / iPadOS arm64 | UIKit 生命周期和 CAMetalLayer | Metal |
| Linux x64 | X11／XWayland，原生 Wayland 表面为后续目标 | Vulkan |
| Android | NativeActivity 或只负责系统服务的 Activity | Vulkan |

系统入口传递窗口、输入、尺寸和生命周期。Wang AOT 直接管理帧提交和 GPU 对象。Editor 视口、停播预览和 Player 共享场景、材质、资源上传和帧数据契约。关闭预览只暂停预览时钟。每个平台继续遵循项目的 Full AOT、WBC 解释和 Hybrid 产物规范。

把稳态逐帧分配、重复上传和同步等待作为性能门禁。帧槽随 CPU/GPU 并行和输入延迟实测调整。Metal 使用 Xcode，D3D12 使用 PIX，Vulkan 使用验证层和 RenderDoc。每台宿主分别验收窗口重建、失焦恢复、同步与呈现、预览暂停、长跑内存和目标平台成品。

## 1. 代码结构（固定）

```
src/graphics/
├── Device.wang      # GraphicsDevice 接口 + capabilities 数据结构 + 注册表
├── Vulkan.wang      # Vulkan 离屏探针（Windows / Linux）
├── Webgpu.wang      # WebGPU 实现（wasm）
└── Metal.wang       # Metal 设备描述符校验
```

单一接口 `GraphicsDevice`，六个方法：

```
create_buffer(desc) -> Buffer
create_texture(desc) -> Texture
create_pipeline(desc) -> Pipeline
begin_frame() -> void
end_frame() -> void
submit() -> void
```

能力查询 `capabilities() -> GraphicsCapabilities`，至少返回：
- `texture_formats: string[]`（支持的颜色格式）
- `max_texture_size: int`
- `supports_compute: bool`
- `supports_storage_buffer: bool`

**上层必须按 capabilities 分支，不许假设三个后端一致。** 缺能力时给明确错误，不静默降级。

未链接的后端被调用时：

```
graphics: backend "metal" not available in this build
```

## 2. shader 链（一份 IR，三个发射器）

```
.wshader ──wsc──> 自有 IR ──> SPIR-V（Vulkan）/ WGSL（WebGPU）/ MSL（Metal）
```

小品：MSL → `metallib` 默认走运行时 `newLibraryWithSource`，构建期可选 Xcode 预编译（需给启动耗时对比，两个数字都要实测）。

## 3. 验收（三后端各算各的）

### Vulkan

`Probe()` 和 `DrawTriangleProbe()` 在 Windows 查找 `vulkan-1.dll`，在 Linux 查找 `libvulkan.so.1`。`OffscreenLinked()` 只检查加载器入口。设备与设备命令分别由 `vkGetInstanceProcAddr`、`vkGetDeviceProcAddr` 获取。探针拒绝 CPU 适配器，缺加载器、设备和队列时返回原因。

在本机执行 `pwsh -NoProfile -File tools/be.ps1 test GraphicsBackends` 可运行无窗口检查。在 macOS，探针明确报告系统不受支持。`Linked()` 仍只供已有的 Windows 调用方使用。

Linux 的 `WsiProbeX11` 从调用方借用 `Display*` 和 X11 `Window`，通过 `VK_KHR_xlib_surface` 创建 Vulkan 表面，并检查硬件、队列、格式、可绘制尺寸及呈现模式。调用方先销毁交换链，再执行 `WsiRelease` 和关闭 X11 窗口。X11 Player 使用 Vulkan 设备命令、SPIR-V、交换链和 D32 深度附件。参见 [Khronos Xlib 表面接口](https://docs.vulkan.org/refpages/latest/refpages/source/vkCreateXlibSurfaceKHR.html)，[设备命令分派](https://docs.vulkan.org/refpages/latest/refpages/source/vkGetDeviceProcAddr.html)。

在有 Vulkan GPU 和 X11／XWayland 的本机 Linux 环境可运行表面检查：

```powershell
. ./scripts/guard.ps1
Invoke-BeProcess (Get-Wang) @('run','tests/VulkanX11Probe.wang') 30
Invoke-BeProcess (Get-Wang) @('run','tests/VulkanX11Probe.wang','--','--present') 30
pwsh -NoProfile -File tools/linux/compile-shaders.ps1 -OutDir build/linux-shaders
Invoke-BeProcess (Get-Wang) @('run','tests/VulkanX11Probe.wang','--','--mesh','build/linux-shaders') 30
```

`VULKAN_X11_SURFACE_OK`、`VULKAN_X11_PRESENT_OK` 和 `VULKAN_X11_MESH_OK` 分别报告表面查询、清屏提交和网格提交。Linux 硬件验证待补。

Linux x64 Player 使用本机 GNU Wang 工具链、X11／XWayland、Vulkan 驱动、`glslangValidator` 和 `spirv-val`。先执行 `pwsh -NoProfile -File tools/linux/test-player.ps1` 复核场景、SPIR-V 和 WBC。该检查也可在 Apple Silicon 使用同一 Wang Release 的 Embed，无窗口运行实际 Linux 目标 WBC。

```powershell
pwsh -NoProfile -File tools/player.ps1 linux -OutDir build/linux-color
Push-Location build/linux-color
try { ./BlackEnginePlayer } finally { Pop-Location }
```

`-Project` 接受无贴图、无音频的 3D 工程，按项目标识打包完整 WBC，并以固定 tick 执行。键盘绑定沿用工程配置。此轮支持固定素材包，贴图、2D、手柄、粒子、后处理和联机有明确拒绝。完整默认模板需要贴图和音频，因此当前只验证独立的无贴图工程副本。

1. `vkGetInstanceProcAddr` 运行期探测，经 `vkCreateInstance` 枚举物理设备，输出 **GPU 名、Vulkan 版本和本地显存**。Windows 历史实测为 `NVIDIA GeForce RTX 2080 SUPER api=4211029 vram=7987.00 MB`。
2. 离屏 image → clear → 拷贝到 host-visible buffer → map 回读链路打通（B8G8R8A8，transfer 路径）。
3. **图形管线 / 画三角形回读：`[implemented]`**（本机实测，2026-12-11）。`src/graphics/Vulkan.wang` 的
   `draw_triangle_probe(width, height)` 走完整链路：instance → device → render pass →
   graphics pipeline → 离屏 `B8G8R8A8_UNORM` image → 清屏 + 3 顶点 → image barrier →
   `vkCmdCopyImageToBuffer` → map 回读。64×48 实测非清屏像素 384 个，中心像素
   `BGRA=(25,204,25,204)`（片元常量色）；320×180 同样通过。测试：
   `wang test tests\GraphicsBackends.test.wang vulkan_triangle_probe -j 1`。

   曾经 `vkCreateGraphicsPipelines = -13 (VK_ERROR_UNKNOWN)`，根因按修复顺序：
   1. SPIR-V 入模时按“大端字”拼装，字节序颠倒。`vkCreateShaderModule` 不校验，
      直到管线创建才失败。正确写法：字节 k 权重 `256^k`，字节内高半字节在前。
   2. `VkGraphicsPipelineCreateInfo.basePipelineIndex` 传 0 且 `basePipelineHandle` 为空；
      应为 `-1`。
   3. `VkPipelineColorBlendStateCreateInfo`：`attachmentCount@28`、`pAttachments@32`
      （旧代码写在 @32/@40）。
   4. `VkPipelineRasterizationStateCreateInfo.lineWidth@56` 必须为 1.0（旧代码留 0）。
   5. `vkCmdPipelineBarrier` 的 image barrier 被放进 memory barrier 参数位
      （计数/指针整体错位）。
   6. `VkBufferImageCopy`：`imageSubresource` 是 16 字节（aspect@16、mip@20、
      baseArrayLayer@24、layerCount@28），`imageOffset@32`，`imageExtent@44`
      （不是 @40）；旧代码把 baseArrayLayer 写成 1，越界。

   关于颜色格式：`B8G8R8A8_UNORM` 的 `optimalFeatures=0x1dd83` **包含**
   `COLOR_ATTACHMENT_BIT(0x80)`。此前“缺 COLOR_ATTACHMENT_BIT”的结论是把
   `0x10`（`STORAGE_TEXEL_BUFFER_BIT`）当成了颜色附件掩码。

   仍未接线的部分（保持 `[partial]` 的后半）：深度附件、交换链与窗口。
   UBO + 描述符集 + 顶点缓冲（`draw_ubo_probe`）与纹理采样器（`draw_texture_probe`）已落地。
   **UBO + 描述符集 + 顶点缓冲：`[implemented]`**（2026-12-11）。`draw_ubo_probe(w, h, tx, ty, tz)`
   使用 wsc 生成的 SPIR-V（vertex/fragment 双入口，经官方 `spirv-val` 校验：220 words /
   880 B，sha256 `351ae71b…`），三角形顶点来自 vertex buffer，MVP 来自
   set 0 binding 0 的 uniform buffer。64×48 实测：identity 384 像素、中心
   `BGRA=(25,204,25,204)`；x 平移 -0.75 后 336 像素、中心不再被覆盖；平移 +3.0 后 0 像素。
   若描述符未写入/未绑定，UBO 读出全零矩阵，任何平移都不会产生像素，因此该对比同时证明
   描述符写入与绑定生效。MVP 以原始 float32 位模式传入（Wang 无 float32 bitcast）。

   **纹理 + 采样器 + BC1 描述符：`[implemented]`**（2026-12-11）。`draw_texture_probe(w, h, tx)`
   用 wsc 生成的 SPIR-V（`tex2D` + sampler，292 words / 1168 B，sha256 `bad3b336…`，
   官方 `spirv-val` 通过）画全屏 quad：8×8 BC1 纹理（2×2 个纯色块）、nearest + repeat 采样器、
   combined image sampler 在 set 0 binding 1（UBO 在 binding 0）。64×48 回读四点（象限中心）
   与软件 `texture_sample` **逐位一致**：红 / 绿 / 蓝 / 黄四块，GPU BGRA 与软件 RGB 相同。
   这同时验证了硬件 BC1 解码与软件解码（位复制展开）一致。wsc 的材质纹理 binding 从 0 改为
   接在 set 0 UBO 之后（此前与 UBO 撞 binding 0）。

   深度附件（2026-12-11 更正）：此前 `[blocked] 驱动格式可见性异常` 的结论**错误**。
   根因是自己把 `VK_IMAGE_TILING_LINEAR(1)` 当成 OPTIMAL 传了：深度格式不接受 LINEAR。
   用 OPTIMAL(0) 重测，同一 Wang FFI 进程：
   `vkGetPhysicalDeviceImageFormatProperties(D32, 2D, OPTIMAL, DEPTH_STENCIL)` 返回 0；
   `vkGetPhysicalDeviceFormatProperties(D16/D32/D24S8)` 的 optimalTilingFeatures 含
   `DEPTH_STENCIL_ATTACHMENT(0x400)`；`vkCreateImage` 成功。
   **仍未解决**：一旦 subpass 真正引用深度附件，render pass 不产出任何输出（连颜色 clear
   都没有），而 `vkCreateRenderPass` / `vkCreateFramebuffer` / `vkCreateGraphicsPipelines`
   全部返回 0。已试：正确的 depth-stencil 字段偏移（flags@16 → depthTest@20 /
   depthWrite@24 / compareOp@28）、loadOp CLEAR/LOAD、initialLayout UNDEFINED/ATTACHMENT、
   compareOp LESS/ALWAYS、显式 subpass dependency、usage 0x20、OPTIMAL tiling，均无效。
   **已做 C 参考对照**：用真实 Vulkan 头文件在 MSVC 下构造同一配置（颜色 LINEAR + 深度
   OPTIMAL、双附件 render pass、subpass 深度引用、双 clear value），颜色 clear 回读
   `nonzero=3072/3072`。因此配置本身合法，问题在 Wang FFI 调用侧（结构体字段或调用序列）。
   **hex 逐字段对比（2026-12-11）**：att/sub/rpb/fbci 与 C 参考逐字节 diff，唯一不一致
   是 storeOp：颜色附件写成 DONT_CARE(1) 而不是 STORE(0)，深度 stencilStoreOp 写成 2
   而不是 1。已修正颜色 storeOp（现为 STORE）。深度仍不出画，已收窄到：
   - render pass + 深度引用 + 不 draw：颜色 clear 正常；
   - depth-stencil state + draw（无深度引用）：正常；
   - 深度引用 + draw：整条命令缓冲被丢弃（连 clear 都没有），即使 depthTest/Write 关闭；
   - 去掉 depth-stencil state 也无效。
   C 参考证明该 render pass 配置合法，所以问题在 Wang FFI 侧剩余结构体或调用序列。
   **C 参考也失败（2026-12-11，重要更正）**：把同一 draw 写进 C 参考后，C 侧同样回读
   全零（连颜色 clear 都没有）；同一 C 程序去掉深度附件后 draw 正常（384 像素），
   带深度附件但不 draw 时 clear 正常。因此这**不是 Wang FFI 的问题**，而是两者共用的
   深度 + draw 配置问题（或本机驱动怪癖）。已排除：全部主要结构体字段（逐字节一致）、
   storeOp、显式 subpass dependency、depthTest/Write 开关、loadOp/initialLayout、
   compareOp、tiling、usage、内存类型。
   下一步：需要可用的 validation layer 输出，或一个外部最小 Vulkan 深度示例对照。
   Validation layer 本机不可用：`VkLayer_khronos_validation.dll` 的 `LoadLibrary` 返回
   127（各依赖 DLL 可单独加载；根因是随附 `libstdc++-6.dll` 缺少该 layer 需要的 C++ 符号，
   全机无匹配版本）；而 debug messenger 本身已在 C 参考里验证可用。
   另已试：交换附件顺序（深度 0 / 颜色 1）同样失败。
   结论：本机 Vulkan 的「深度附件 + draw」在标准 C 程序里就不可用，属环境/驱动层面；
   Wang 引擎的可用渲染路径是软件光栅。深度支持不写成已实现。
4. 缺加载器时明确报告当前系统的 Vulkan 库名。无可用 Vulkan GPU 时返回失败。
5. SPIR-V 入模前校验：魔数 `03022307`、长度、sha256 三重比对；截断 / 损坏显式拒绝。已登记指纹：`unlit.spv` 1164 B / `0ba28ead…47823d0`，`pbr_lit.spv` 1316 B / `9d29b199…ab69ba`。

### WebGPU

1. wasm 产物在浏览器拿到 `GPUAdapter` 与 `GPUDevice`
2. WGSL 管线出图
3. 出不来就写 `[blocked]` + 原因（例如 wasm 宿主 `has_gpu=false`），**不许假装**

可选 [ShaderGraph](../packages/BlackEngine-ShaderGraph/README.md) 已能离线生成 WGSL 片元源码；2026-12-25 在 Chrome 硬件 WebGPU（macOS Apple M4，`apple metal-3`，非回退）用 `createShaderModule` 验证 `Rim` 与全节点图 0 编译错误。`src/graphics/Webgpu.wang` 的引擎设备桥尚未接这条产物，不能把源码编译当成 WebGPU 管线已经出图。

### Metal

共享 GraphicsDevice 可以生成 MSL 并检查描述符，实际 Metal 设备还未接入。iOS Player 使用独立的 Metal 宿主。macOS 的 Wang GUI Metal 探针验证了原生窗口呈现、深度和 RGB 拾取。独立试验程序读取工程烘焙的 21,678 个 BE2 三角形，在 Apple M4 上得到 1920×1080 Metal 读回。macOS Editor 仍需迁移窗口合成、Scene 材质和选取，正式游戏 Player 也需接入导出流程。

### 跨后端

1. 三后端各跑同一场景（Cube + 光照 + 阴影），三张图并列存档
2. 亮度/色调差异必须解释来源：gamma、色彩空间、精度、纹理格式——不许无视
3. 写一个"storage buffer 不可用"的分支用例，证明 capabilities 分支真被上层用到

## 4. 平台矩阵同步

- [微信与抖音小游戏](mini-games.md)单独导出平台 Canvas WebGPU 工程，不使用 HTML 或 WebGL。仅支持宿主暴露可用 WebGPU 接口的设备。
- 区分 Vulkan 设备路线、可安装 Player 与 D3D12 静态回读

## 5. 外部依赖

| 依赖 | 阶段 | 能否去掉 |
|---|---|---|
| 系统 Vulkan loader（`vulkan-1.dll` / `libvulkan.so.1`） | 运行期 | 不能（驱动提供，系统级，属允许的系统依赖） |
| NDK | Android 打包 | 不能 |
| Xcode `metal` | iOS 路线 ① | 可选（默认运行时编译） |
| MSVC 链接器 | Windows 原生编译 | `[blocked]` |
| 第三方 shader 编译器 | — | **0 个** |
