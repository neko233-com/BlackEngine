# GPU 场景与后处理

实现：`src/graphics/gpu_scene.wang`（纯 Wang + Vulkan FFI，无 C/C++ 源码）。
测试：`tests/gpu_scene.test.wang`。本文件只描述会改变行为的事实。

## 1. 语义

`scene_frame(sc: scene.Scene, cam: scene.Camera, w: int64, h: int64) -> SceneFrame`

一次调用内完整跑完两个离屏 pass，创建/销毁全部 Vulkan 资源，不持有全局可变状态：

1. 取 `sc.entities` 中 `visible == true` 的实体，按 `mesh.indices` 拆三角形；
   顶点经实体 `mat4_trs` 变换到世界空间（世界坐标写入顶点缓冲，
   投影交给 GPU 的 UBO）。
2. `viewProj` 由相机位置、目标、上方向和垂直 FOV、宽高比、近远面生成。使用透视投影，翻转 Y，裁剪空间深度范围为 [0,w]。软件对照先做齐次裁剪、再做透视除法。非法相机返回错误。
   矩阵以 IEEE-754 binary32 位型写入 UBO（`f32_bits`），
   和 `vulkan.wang` 的 `draw_ubo_probe` 同一手法。
3. 顶点格式 `vec4 pos (location 0) + vec2 uv (location 1)`，stride 24。
   材质 `albedo` 打包成一张 N×1 R8G8B8A8调色板纹理，每个三角形用
   `(index+0.5)/N` 的 u 选中自己的 texel —— 颜色来自材质，不是硬编码。
4. **场景 pass**：渲染到离屏 R8G8B8A8 image（无深度附件），
   render pass finalLayout = `SHADER_READ_ONLY_OPTIMAL`。
5. 在两 pass 之间插入显式 barrier（ COLOR_ATTACHMENT_OUTPUT → FRAGMENT_SHADER，
   COLOR_ATTACHMENT_WRITE → SHADER_READ）。实测这一步不可省：省略时
   post pass 采样到全黑（治理原因是同一 command buffer 内两个 render pass
   之间没有隐含执行依赖）。
6. **后处理 pass**：全屏四边形采样上一步离屏图作为纹理，片元做
   Reinhard tonemap `c' = c / (c + 1)`；写回第二张 R8G8B8A8 image。
   shader 是以 `probetex_spv_hex`（wsc 产出的采样 shader）为底，
   只替换片元函数体生成的内嵌 SPIR-V，入口仍为 `vertex` / `fragment`。
7. 两张图都 copy 到 host-visible buffer 回读，转成 `image.Image`：
   - 与软件光栅（同场景、同投影、像素中心重心覆盖）比覆盖数与覆盖像素颜色；
   - 与 `src/render/post.wang` 的 `post.tonemap` 比颜色差异（不要求逐位）。

失败显式：`ok=false` + `error` 写明阶段，不静默降级；
loader 缺失时 `error` 为 `vk.vulkan_loader_missing()` 原文。
窗口/交换链创建由 `tests/gpu_scene.test.wang` 用 `swap.wsi_probe` 单独断言；
渲染本身走离屏路径（任务允许“离屏颜色 image 或 swapchain”）。

## 2. 命令

```powershell
$w = "C:\Users\14170\Desktop\Code\neko233-Projects\wang\target\debug\wang.exe"
& $w check src\graphics\gpu_scene.wang
& $w check tests\gpu_scene.test.wang
& $w test tests\gpu_scene.test.wang -j 1
& $w test tests\gpu_scene.test.wang -j 1 --native
```

## 3. 旧正交路径历史数据（RTX 2080 SUPER / Vulkan 1.4.341，64×48）

当前透视路径的验收命令为 `pwsh -NoProfile -File scripts/verify-native-frame.ps1`；见 [当前基准](visual-verification.md)。以下历史数据不作为新路径的期望值。

场景：2 个可见三角形（albedo `0xDC3030` 红、`0x3030DC` 蓝）+ 1 个 `visible=false`
的绿色三角形（用于验证可见性过滤）。输入 `(state, dt)` 纯函数：无墙钟、无随机。

| 项 | 实测 |
|---|---|
| `device_result` / `submit_result` / `wait_result` | 0 / 0 / 0 |
| `gpu_pixels` / `sw_pixels` | 120 / 120 |
| `overlap_pixels` / `union_pixels` | 120 / 120（100% 覆盖一致） |
| `color_match` | 120 / 120（覆盖像素颜色逐位相同） |
| `post_nonblack` / `cpu_nonblack` | 120 / 120（按像素计） |
| `avg_diff` / `max_diff`（GPU tonemap vs CPU `post.tonemap`） | 0.0 / 0 |
| 场景像素 (22,31) | `0xDC3030` = (220,48,48) |
| 后处理像素 (22,31) | (118,40,40) = CPU Reinhard 整数值 |
| `image.frame_hash` 双跑 | scene `-8662536570063463`，post `3380427511011671`，两次相同且非 0 |
| 解释器测试 | 5/5（双跑用例约 11.6s，场景帧约 1.4s） |
| native AOT 测试 | 5/5 |

解释：`Ptr.Resolve` 在 native 下要求导出名是字符串字面量，因此实现里全部
直接写 `Ptr.Resolve("vulkan-1.dll", "vkXxx")`，不经过字符串参数包装。

## 4. 验收映射

| 任务项 | 状态 | 证据 |
|---|---|---|
| 场景三角形 → 顶点缓冲 + UBO viewProj（f32 位型） | done | `gpu_scene_frame_valid`，`color_match=120` |
| ≥2 个不同颜色/位置，颜色来自材质 albedo | done | 红/蓝两三角形 + 调色板纹理 |
| 与软件光栅同场景覆盖/颜色对照 | done | `overlap=union=120`，`color_match=120` |
| 离屏结果作纹理的全屏 pass + tonemap | done | 内嵌 SPIR-V，`post_nonblack=120` |
| 与 `post.wang` CPU 结果对比 | done | `avg_diff=0.0`，`max_diff=0` |
| `if !vk.linked() { return; }` 保护 | done | 测试中 4 个 GPU 用例 |
| 窗口/swapchain 创建成功 | done | `gpu_scene_swapchain_ready` |
| 每个 pass 返回 0、回读非黑 | done | `device/submit/wait=0`，`gpu_pixels>0` |
| 双跑 hash | done | `gpu_scene_double_run_hash` |
| 解释器 + native 双套件 | done | 均 5/5 |

## 5. 边界 / 阻塞

- **[planned] 场景深度附件**：独立 D32 探针已跑通，但场景 pass 仍不做深度测试/写入；重叠三角形由绘制顺序决定。
- 不写 swapchain present：结果落在两张离屏 image，通过回读对照；
  WSI 只用于断言窗口/swapchain 可创建。
- 后处理目前只有 tonemap；bloom / blur / 色彩分级未做（CPU 侧见
  `docs/post-processing.md`）。
- SPIR-V 为手改内嵌 hex，未跑 `spirv-val`（本机无该工具）；
  以 `vkCreateShaderModule` + `vkCreateGraphicsPipelines` 返回 0 且出图非空作为验证。
- shader 纹理采样依赖片元输入 uv，要求顶点缓冲同时提供 pos/uv；
  单独改顶点布局需同步改 `make_pipe` 的 `vici`。

### 并发注意

`gpu_scene` / `window_win32` / `graphics_backends` 都真实访问 Vulkan loader 与 GPU。并行跑全套时偶发 3 个失败（第一次 `-j 4` 出现，重跑、native `-j 4`、解释器 `-j 1` 全绿）。分车道文件测试均稳定；需要严格复现时用 `-j 1`。
